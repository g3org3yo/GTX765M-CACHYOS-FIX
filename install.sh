#!/usr/bin/env bash
#
# GTX765M-CACHYOS-FIX Offline Rescue Installer  (XFCE / X11)
# Version: 2.3.0-xfce-x11-experimental
#
# Target : NVIDIA GeForce GTX 765M (Kepler/GK106M, PCI 10de:11e2 on tested unit)
# Goal   : NVIDIA 470xx + CachyOS kernel(s) + Xorg + XFCE + LightDM + X11
#          (NO Plasma, NO Wayland, NO permanent nomodeset)
#
# This is a CONTROLLED RESCUE for a CachyOS install whose graphical session is
# already black. It performs preflight checks, backs up current config, installs
# the 470xx/Xorg/XFCE/LightDM stack from the bundled offline repository, builds
# DKMS for the installed kernels, rebuilds initramfs and prints a PASS/FAIL block.
#
# Usage (from this directory, inside the installed CachyOS TTY):
#   sudo bash ./INSTALL.sh
#
set -uo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly PACKAGE_DIR="${SCRIPT_DIR}/packages"
readonly CONFIG_DIR="${SCRIPT_DIR}/config"
readonly BACKUP_ROOT="/root/gtx765m-cachyos-backup-$(date +%Y%m%d-%H%M%S)"
readonly LOG_FILE="/var/log/gtx765m-cachyos-install.log"
readonly SHA256_FILE="${PACKAGE_DIR}/SHA256SUMS"
readonly REPO_NAME="offline"

readonly TARGET_PCI_VENDOR="10de"
# GeForce GTX 765M (Kepler/GK106M) device IDs. The tested unit reported 10de:11e2.
readonly PCI_DEVICES=(11e2 11dd 11e1)

# 19 DIRECT targets present in the offline repository (repo closure ~360 pkgs).
readonly TARGETS=(
    nvidia-470xx-dkms
    nvidia-470xx-utils
    nvidia-470xx-settings
    opencl-nvidia-470xx
    lib32-nvidia-470xx-utils
    lib32-opencl-nvidia-470xx
    libxnvctrl-470xx
    linux-cachyos-lts
    linux-cachyos-lts-headers
    xorg-server
    xfce4-session
    xfwm4
    xfdesktop
    xfce4-panel
    xfce4-settings
    thunar
    xfce4-terminal
    lightdm
    lightdm-gtk-greeter
)

# ─────────────────────────── logging ───────────────────────────
log(){ local lvl="$1"; shift; printf '[%s] [%s] %s\n' "$(date '+%F %T')" "$lvl" "$*" | tee -a "$LOG_FILE"; }
info(){ log INFO "$@"; }
warn(){ log WARN "$@"; }
err(){  log ERROR "$@"; }
ok(){   log SUCCESS "$@"; }
step(){ log STEP "=== $* ==="; }
die(){ err "$@"; err "Installation FAILED. See $LOG_FILE"; exit 1; }

# Return success if a kernel module exists under $1 as either $2 or $2.zst.
# CachyOS ships compressed modules (.ko.zst); checking only .ko is a false negative.
module_present(){
    local dir="$1" mod="$2"
    [[ -n "$dir" && -d "$dir" ]] || return 1
    find "$dir" -type f \( -name "$mod" -o -name "${mod}.zst" \) 2>/dev/null | grep -q .
}

# ─────────────────────────── preflight ─────────────────────────
preflight(){
    step "Preflight checks"
    [[ $EUID -eq 0 ]] || die "Must run as root (use sudo)."

    [[ -f /etc/os-release ]] || die "/etc/os-release missing."
    # shellcheck disable=SC1091
    . /etc/os-release
    if [[ "${ID:-}" != "cachyos" && "${ID:-}" != "arch" ]]; then
        die "Not CachyOS/Arch. Detected ID=${ID:-unknown}."
    fi
    info "OS: ${PRETTY_NAME:-unknown}"

    [[ "$(uname -m)" == "x86_64" ]] || die "Requires x86_64 (got $(uname -m))."

    # x86-64-v3 microarchitecture (packages are *_v3)
    if ! grep -qw avx2 /proc/cpuinfo || ! grep -qw bmi2 /proc/cpuinfo \
       || ! grep -qw fma /proc/cpuinfo || ! grep -qw f16c /proc/cpuinfo \
       || ! grep -qw movbe /proc/cpuinfo; then
        if [[ "${GTX765M_FORCE:-0}" == "1" ]]; then
            warn "CPU lacks some x86-64-v3 flags; continuing due to GTX765M_FORCE=1."
        else
            die "CPU does not report full x86-64-v3 support (avx2/bmi2/fma/f16c/movbe). Repo is *_v3. Re-run with GTX765M_FORCE=1 to override."
        fi
    else
        info "CPU supports x86-64-v3."
    fi

    # GPU identity
    if ! lspci -nn -d "${TARGET_PCI_VENDOR}:" 2>/dev/null | grep -qE 'VGA|3D|Display'; then
        die "No NVIDIA (10de) display device found via lspci."
    fi
    local gpu; gpu="$(lspci -nn -d "${TARGET_PCI_VENDOR}:" | head -1)"
    info "NVIDIA device: $gpu"
    local matched="" id
    for id in "${PCI_DEVICES[@]}"; do
        echo "$gpu" | grep -qi "$id" && matched="$id"
    done
    if [[ -n "$matched" ]]; then
        ok "Confirmed NVIDIA Kepler GTX 765M-class GPU (10de:${matched})."
    else
        warn "PCI ID not in the known GTX 765M set (${PCI_DEVICES[*]})."
        read -rp "Continue anyway? [y/N] " -n1 ans; echo
        [[ "${ans:-}" =~ ^[Yy]$ ]] || die "Aborted by user."
    fi

    # Hybrid / Optimus detection (report only, no forced config)
    local igpu; igpu="$(lspci -nn -d 8086: 2>/dev/null | grep -iE 'VGA|3D|Display' | head -1 || true)"
    if [[ -n "$igpu" ]]; then
        warn "Intel iGPU present: $igpu"
        warn "Likely Optimus/hybrid. No static Xorg config will be written; runtime test decides."
    else
        info "No Intel display device detected (discrete-only likely)."
    fi

    # Current state report
    info "Running kernel: $(uname -r)"
    info "Enabled display-manager: $(for d in lightdm sddm plasmalogin gdm; do systemctl is-enabled "$d.service" 2>/dev/null && echo "$d"; done | tr '\n' ' ')"
    local np; np="$(pacman -Qs '^nvidia' 2>/dev/null | awk '{print $1}' | tr '\n' ' ' || true)"
    info "Installed NVIDIA pkgs: ${np:-none}"
    local tp; tp="$(for p in xfce4-session lightdm xorg-server; do pacman -Q "$p" &>/dev/null && echo -n "$p "; done)"
    info "Installed target pkgs: ${tp:-none}"

    # Offline repo sanity
    [[ -d "$PACKAGE_DIR" ]] || die "Missing packages/ directory: $PACKAGE_DIR"
    local nz; nz="$(find "$PACKAGE_DIR" -name '*.pkg.tar.zst' | wc -l)"
    (( nz >= 300 )) || die "Offline repo looks incomplete ($nz *.pkg.tar.zst found, expected ~360)."
    info "Offline packages: $nz archives."
    [[ -f "${PACKAGE_DIR}/offline.db" ]] || die "offline.db missing."
    ok "Preflight passed."
}

# ─────────────────────────── backup ────────────────────────────
backup(){
    step "Backing up current configuration to $BACKUP_ROOT"
    mkdir -p "$BACKUP_ROOT"
    tar -czf "$BACKUP_ROOT/etc-backup.tar.gz" -C / etc 2>/dev/null \
        && info "Saved /etc archive." || warn "Could not archive /etc (continuing)."

    cp -a /etc/mkinitcpio.conf "$BACKUP_ROOT/mkinitcpio.conf" 2>/dev/null || true
    [[ -d /etc/mkinitcpio.conf.d ]] && cp -a /etc/mkinitcpio.conf.d "$BACKUP_ROOT/" 2>/dev/null || true
    [[ -d /etc/modprobe.d ]] && cp -a /etc/modprobe.d "$BACKUP_ROOT/" 2>/dev/null || true
    [[ -d /etc/X11 ]] && cp -a /etc/X11 "$BACKUP_ROOT/" 2>/dev/null || true
    [[ -d /etc/lightdm ]] && cp -a /etc/lightdm "$BACKUP_ROOT/" 2>/dev/null || true

    pacman -Q > "$BACKUP_ROOT/pacman-Q-pre.txt" 2>/dev/null || true
    pacman -Qs nvidia > "$BACKUP_ROOT/pacman-Qs-nvidia-pre.txt" 2>/dev/null || true
    uname -a > "$BACKUP_ROOT/uname-a.txt" 2>/dev/null || true
    ls /usr/lib/modules > "$BACKUP_ROOT/modules-dirs.txt" 2>/dev/null || true
    systemctl get-default > "$BACKUP_ROOT/default-target.txt" 2>/dev/null || true
    lspci -nnk > "$BACKUP_ROOT/lspci-nnk.txt" 2>/dev/null || true
    for d in lightdm sddm plasmalogin gdm; do
        systemctl is-enabled "$d.service" >/dev/null 2>&1 && echo "$d=enabled" || echo "$d=disabled"
    done > "$BACKUP_ROOT/display-managers.txt" 2>/dev/null || true
    ls /usr/share/xsessions > "$BACKUP_ROOT/xsessions-pre.txt" 2>/dev/null || true

    ok "Backup complete: $BACKUP_ROOT"
}

# ─────────────────────────── verify ────────────────────────────
verify_packages(){
    step "Verifying package checksums"
    if [[ -f "$SHA256_FILE" ]]; then
        if ( cd "$PACKAGE_DIR" && sha256sum -c "$SHA256_FILE" --quiet 2>/dev/null ); then
            ok "All package SHA-256 checksums verified."
        else
            err "Checksum verification failed. Do NOT continue with a corrupted repo."
            ( cd "$PACKAGE_DIR" && sha256sum -c "$SHA256_FILE" 2>&1 | grep -v ': OK$' | head -20 ) | tee -a "$LOG_FILE"
            die "Refusing to install: package integrity check failed."
        fi
    else
        warn "No SHA256SUMS file; skipping checksum verification."
    fi
}

# ─────────────────────────── install ───────────────────────────
install_packages(){
    step "Installing XFCE + Xorg + LightDM + NVIDIA 470xx + LTS (offline repo)"
    local tmpconf; tmpconf="$(mktemp /tmp/gtx765m-pacman.XXXXXX.conf)"
    cat > "$tmpconf" <<EOF
[options]
HoldPkg = pacman glibc
Architecture = auto
SigLevel = Optional TrustAll
LocalFileSigLevel = Optional

[${REPO_NAME}]
SigLevel = Optional TrustAll
Server = file://${PACKAGE_DIR}
EOF
    info "Pacman config: $tmpconf (repo Server=file://$PACKAGE_DIR)"

    if ! pacman --config "$tmpconf" -Sy >>"$LOG_FILE" 2>&1; then
        err "Failed to sync offline repo DB."; rm -f "$tmpconf"; die "Repo sync failed."
    fi

    info "Transaction targets: ${TARGETS[*]}"
    # --needed skips current pkgs; --noconfirm auto-accepts conflict replacement
    # (e.g. nvidia-utils -> nvidia-470xx-utils). Normal transaction, no -Rdd.
    if pacman --config "$tmpconf" -S --needed --noconfirm "${TARGETS[@]}" >>"$LOG_FILE" 2>&1; then
        ok "Package transaction completed."
    else
        err "Pacman transaction failed. Last 40 log lines:"
        tail -40 "$LOG_FILE" >&2
        rm -f "$tmpconf"
        die "Package install failed. Keep USB + logs; do not reboot."
    fi
    rm -f "$tmpconf"
    ok "All targets installed from offline repo."
}

# ─────────────────────────── kernel/dkms ───────────────────────
kernel_dkms(){
    step "Building NVIDIA 470xx DKMS for installed kernels + initramfs"
    pacman -Q linux-cachyos-lts &>/dev/null || die "linux-cachyos-lts not installed."
    pacman -Q linux-cachyos-lts-headers &>/dev/null || die "linux-cachyos-lts-headers not installed."

    local ltsdir; ltsdir="$(ls -d /usr/lib/modules/*-cachyos-lts 2>/dev/null | head -1 || true)"
    [[ -n "$ltsdir" ]] || die "No /usr/lib/modules/*-cachyos-lts directory found."
    info "LTS kernel modules dir: $ltsdir"

    rm -f /etc/mkinitcpio.conf.d/10-chwd.conf /etc/mkinitcpio.conf.d/10-chwd-kms.conf 2>/dev/null || true
    cat > /etc/modprobe.d/nvidia-470xx-gtx765m.conf <<'EOF'
# GTX 765M (Kepler) — NVIDIA 470xx rescue configuration
options nvidia_drm modeset=1
blacklist nouveau
options nouveau modeset=0
EOF
    info "Wrote /etc/modprobe.d/nvidia-470xx-gtx765m.conf"

    # Build for every installed kernel that has headers. On the tested machine the
    # normal CachyOS kernel and the LTS kernel were both built by DKMS.
    if dkms autoinstall >>"$LOG_FILE" 2>&1; then
        ok "DKMS autoinstall completed."
    else
        warn "dkms autoinstall reported issues; verifying per-kernel below."
    fi
    dkms status >>"$LOG_FILE" 2>&1 || true

    # Verify modules for the LTS kernel and the running kernel.
    # CachyOS ships compressed modules (.ko.zst); accept .ko OR .ko.zst.
    local kdirs=("$ltsdir")
    local runk="/usr/lib/modules/$(uname -r)"
    [[ -d "$runk" && "$runk" != "$ltsdir" ]] && kdirs+=("$runk")

    local kd m missing
    for kd in "${kdirs[@]}"; do
        depmod -a "$(basename "$kd")" >>"$LOG_FILE" 2>&1 || true
        missing=0
        for m in nvidia.ko nvidia-drm.ko nvidia-modeset.ko nvidia-uvm.ko; do
            if module_present "$kd" "$m"; then
                info "module present in $(basename "$kd"): $m"
            else
                err "module MISSING in $(basename "$kd"): $m"; missing=$((missing+1))
            fi
        done
        (( missing == 0 )) || return 1
    done

    if mkinitcpio -P >>"$LOG_FILE" 2>&1; then
        ok "initramfs rebuilt for all kernels."
    else
        warn "mkinitcpio -P reported errors; check log."
    fi
    return 0
}

# ─────────────────────────── desktop ───────────────────────────
configure_desktop(){
    step "Configuring LightDM (XFCE/X11 default) — no Wayland"
    mkdir -p /etc/lightdm/lightdm.conf.d
    if [[ -f "${CONFIG_DIR}/90-gtx765m-xfce.conf" ]]; then
        cp -f "${CONFIG_DIR}/90-gtx765m-xfce.conf" /etc/lightdm/lightdm.conf.d/90-gtx765m-xfce.conf
        info "Installed LightDM drop-in (user-session=xfce)."
    else
        cat > /etc/lightdm/lightdm.conf.d/90-gtx765m-xfce.conf <<'EOF'
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=xfce
EOF
        warn "Bundled LightDM drop-in missing; wrote default."
    fi

    systemctl disable --now sddm.service plasmalogin.service gdm.service 2>/dev/null || true
    systemctl enable lightdm.service >>"$LOG_FILE" 2>&1 || warn "Could not enable lightdm.service."
    systemctl set-default graphical.target >>"$LOG_FILE" 2>&1 || true
    ok "LightDM enabled; graphical.target set."
}

# ─────────────────────────── validate ──────────────────────────
validate(){
    step "Post-install validation"
    local fail=0

    local p
    for p in nvidia-470xx-dkms nvidia-470xx-utils nvidia-470xx-settings; do
        pacman -Q "$p" &>/dev/null && info "NVIDIA pkg: $p" || { err "missing: $p"; fail=$((fail+1)); }
    done

    local ltsdir; ltsdir="$(ls -d /usr/lib/modules/*-cachyos-lts 2>/dev/null | head -1 || true)"
    local runk="/usr/lib/modules/$(uname -r)"
    local dkms_ok=0
    if dkms status 2>/dev/null | grep -q '470.256.02'; then dkms_ok=1; fi

    # Accept .ko or .ko.zst in the running kernel OR the LTS kernel.
    local m
    for m in nvidia.ko nvidia-drm.ko nvidia-modeset.ko nvidia-uvm.ko; do
        if module_present "$runk" "$m" || { [[ -n "$ltsdir" ]] && module_present "$ltsdir" "$m"; }; then
            :
        else
            fail=$((fail+1))
        fi
    done

    pacman -Q linux-cachyos-lts linux-cachyos-lts-headers &>/dev/null || fail=$((fail+1))
    pacman -Q xorg-server &>/dev/null || fail=$((fail+1))
    pacman -Q xfce4-session xfwm4 xfdesktop xfce4-panel xfce4-settings thunar xfce4-terminal &>/dev/null || fail=$((fail+1))
    pacman -Q lightdm lightdm-gtk-greeter &>/dev/null || fail=$((fail+1))
    [[ -f /usr/share/xsessions/xfce.desktop ]] || { err "xsessions/xfce.desktop missing"; fail=$((fail+1)); }
    systemctl is-enabled lightdm.service &>/dev/null || fail=$((fail+1))

    echo
    echo "───────────────────────────────────────────────"
    st(){ if [[ $1 -eq 0 ]]; then echo "  $2: PASS"; else echo "  $2: FAIL"; fi; }
    local nv=0; pacman -Q nvidia-470xx-dkms nvidia-470xx-utils &>/dev/null || nv=1
    local xo=0; pacman -Q xorg-server &>/dev/null || xo=1
    local xf=0; pacman -Q xfce4-session xfwm4 xfdesktop xfce4-panel xfce4-settings &>/dev/null || xf=1
    local ld=0; if pacman -Q lightdm lightdm-gtk-greeter &>/dev/null && [[ -f /usr/share/xsessions/xfce.desktop ]]; then :; else ld=1; fi
    local lk=0; pacman -Q linux-cachyos-lts linux-cachyos-lts-headers &>/dev/null || lk=1
    st $nv "NVIDIA 470xx"
    st $dkms_ok "DKMS"
    st $lk "LTS kernel"
    st $xo "Xorg"
    st $xf "XFCE"
    st $ld "LightDM"
    echo "───────────────────────────────────────────────"
    echo

    if (( fail == 0 )); then
        ok "ALL CHECKS PASSED."
        return 0
    else
        err "Validation finished with $fail problem(s)."
        return 1
    fi
}

# ─────────────────────────── main ──────────────────────────────
main(){
    : > "$LOG_FILE" 2>/dev/null || true
    info "GTX765M-CACHYOS-FIX rescue install starting."
    info "Script dir: $SCRIPT_DIR"
    info "Log: $LOG_FILE"

    preflight
    backup
    verify_packages
    install_packages

    local kd=0; kernel_dkms || kd=1
    configure_desktop

    if validate && (( kd == 0 )); then
        echo "Installation completed."
        echo "Reboot and test XFCE/X11 (select CachyOS LTS or your normal kernel)."
        echo "Backup: $BACKUP_ROOT"
        echo "Log   : $LOG_FILE"
    else
        echo "Installation completed with warnings."
        echo "See $LOG_FILE . Do NOT reboot on a FAIL — keep the USB attached."
    fi
}

# Allow the module-detection helper to be unit-tested by sourcing this file.
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
