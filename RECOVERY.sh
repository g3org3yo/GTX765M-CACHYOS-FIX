#!/usr/bin/env bash
#
# GTX765M-CACHYOS-FIX Recovery  (XFCE / X11)
# Version: 2.3.0-xfce-x11-experimental
#
# Purpose: Recover a CachyOS system whose graphical boot failed after INSTALL.sh.
# Run either:
#   - from the installed system's text console (Ctrl+Alt+F3):  sudo bash ./RECOVERY.sh
#   - from a CachyOS Live USB via arch-chroot:                 arch-chroot /mnt bash /root/RECOVERY.sh --offline
#
# It sets a text-console default target, disables LightDM/other DMs, restores
# the pre-change /etc archive if present, and (unless --offline) can try a
# non-forced package rollback from cached archives. It never runs pacman -Rdd.
#
set -uo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly LOG_FILE="/var/log/gtx765m-cachyos-recovery.log"
readonly OFFLINE="${1:-}"

log(){ local lvl="$1"; shift; printf '[%s] [%s] %s\n' "$(date '+%F %T')" "$lvl" "$*" | tee -a "$LOG_FILE"; }
info(){ log INFO "$@"; }
warn(){ log WARN "$@"; }
err(){  log ERROR "$@"; }
ok(){   log SUCCESS "$@"; }
step(){ log STEP "=== $* ==="; }
die(){ err "$@"; exit 1; }

latest_backup(){ ls -dt /root/gtx765m-cachyos-backup-* 2>/dev/null | head -1 || true; }

restore_etc(){
    local bdir="$1"
    [[ -d "$bdir" ]] || { warn "No backup dir: $bdir"; return 1; }
    step "Restoring /etc from $bdir"
    if [[ -f "$bdir/etc-backup.tar.gz" ]]; then
        tar -xzf "$bdir/etc-backup.tar.gz" -C / 2>>"$LOG_FILE" \
            && ok "Restored /etc from archive." || warn "/etc archive restore reported errors."
    else
        # Fall back to selective restore
        [[ -d "$bdir/modprobe.d" ]] && cp -a "$bdir/modprobe.d/." /etc/modprobe.d/ 2>/dev/null || true
        [[ -d "$bdir/mkinitcpio.conf.d" ]] && cp -a "$bdir/mkinitcpio.conf.d/." /etc/mkinitcpio.conf.d/ 2>/dev/null || true
        [[ -f "$bdir/mkinitcpio.conf" ]] && cp -a "$bdir/mkinitcpio.conf" /etc/mkinitcpio.conf 2>/dev/null || true
        [[ -d "$bdir/X11" ]] && cp -a "$bdir/X11/." /etc/X11/ 2>/dev/null || true
        [[ -d "$bdir/lightdm" ]] && cp -a "$bdir/lightdm/." /etc/lightdm/ 2>/dev/null || true
        warn "Selective restore from backup applied (no /etc archive found)."
    fi
}

safe_console(){
    step "Setting safe text-console default"
    systemctl disable --now lightdm.service 2>/dev/null || true
    systemctl disable --now sddm.service plasmalogin.service gdm.service 2>/dev/null || true
    systemctl set-default multi-user.target >>"$LOG_FILE" 2>&1 || true
    ok "Default target set to multi-user (text console). You can now log in on TTY."
}

soft_rollback(){
    step "Attempting non-forced package rollback (best effort)"
    # Only attempted when running with the bundle present and not in --offline chroot path.
    [[ "$OFFLINE" == "--offline" ]] && { info "Offline/chroot mode: skipping package rollback."; return 0; }
    local cache="/var/cache/pacman/pkg"
    local old
    old=$(ls "$cache"/nvidia-utils-*[0-9].pkg.tar.zst "$cache"/nvidia-dkms-*[0-9].pkg.tar.zst 2>/dev/null || true)
    if [[ -n "$old" ]]; then
        info "Found cached prior NVIDIA archives; attempting non-forced reinstall."
        # shellcheck disable=SC2086
        pacman -U --noconfirm $old >>"$LOG_FILE" 2>&1 \
            && ok "Prior NVIDIA stack restored from cache." \
            || warn "Rollback from cache failed (deps); leaving 470xx in place."
    else
        info "No cached prior NVIDIA archives; leaving 470xx installed."
    fi
}

rebuild_boot(){
    step "Rebuilding initramfs (all kernels)"
    if command -v mkinitcpio >/dev/null 2>&1; then
        mkinitcpio -P >>"$LOG_FILE" 2>&1 && ok "initramfs rebuilt." || warn "mkinitcpio reported errors."
    fi
    if command -v grub-mkconfig >/dev/null 2>&1 && [[ -f /boot/grub/grub.cfg ]]; then
        grub-mkconfig -o /boot/grub/grub.cfg >>"$LOG_FILE" 2>&1 && ok "GRUB regenerated." || warn "grub-mkconfig errors."
    fi
}

main(){
    : > "$LOG_FILE" 2>/dev/null || true
    info "GTX765M recovery starting (mode=${OFFLINE:-online})."
    [[ $EUID -eq 0 ]] || die "Must run as root (use sudo)."

    local bdir; bdir="$(latest_backup)"
    if [[ -n "$bdir" ]]; then restore_etc "$bdir"; else warn "No backup found; applying safe defaults only."; fi

    safe_console
    soft_rollback
    rebuild_boot

    ok "RECOVERY COMPLETE."
    echo
    echo "Next steps:"
    echo "  1. Reboot: reboot"
    echo "  2. You will boot to a text console (multi-user.target)."
    echo "  3. Inspect: journalctl -b , /var/log/Xorg.0.log , /var/log/gtx765m-cachyos-install.log"
    echo "  4. To retry graphics: sudo systemctl set-default graphical.target && sudo systemctl enable lightdm ; reboot"
    echo
    echo "From Live USB/chroot: mount root at /mnt (existing Btrfs subvols, do NOT format), copy RECOVERY.sh to /mnt/root/, then:"
    echo "  arch-chroot /mnt bash /root/RECOVERY.sh --offline"
}

main "$@"
