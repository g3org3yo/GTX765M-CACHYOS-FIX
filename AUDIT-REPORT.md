# AUDIT REPORT — GTX765M-CACHYOS-FIX

Audit date: 2026-12-10
Scope: static inspection of the USB bundle plus offline pacman dependency
resolution from the earlier verified run. No installation or reboot was performed
on the target laptop.

## GPU
Target: NVIDIA GeForce GTX 765M, PCI ID `10de:11dd`, Kepler / GK106M.
The installer checks the PCI ID only. It does not prove panel wiring, which GPU
drives the internal display, the presence of an Intel iGPU, or the specific
Optimus implementation of this laptop.

## Driver
NVIDIA 470xx: `470.256.02`.

- `nvidia-470xx-dkms` `470.256.02-22`
- `nvidia-470xx-utils` `470.256.02-22`
- `nvidia-470xx-settings` `470.256.02-3`
- `opencl-nvidia-470xx` `470.256.02-22`
- `lib32-nvidia-470xx-utils` `470.256.02-1`
- `lib32-opencl-nvidia-470xx` `470.256.02-1`
- `libxnvctrl-470xx` `470.256.02-3`

Driver/utils/OpenCL share upstream version 470.256.02; settings and NV-CONTROL are
matching packages from the same series. Declared dependencies and conflicts were
read from each `.PKGINFO`. This verifies metadata and dependency closure, not
successful module load or runtime behaviour.

## Kernel
- CachyOS LTS: `linux-cachyos-lts 6.18.67-1` (`x86_64_v3`)
- Headers: `linux-cachyos-lts-headers 6.18.67-1` (`x86_64_v3`)
- DKMS: `3.5.1-1`

Headers match the kernel version exactly. The installer attempts a DKMS build for
the installed kernel, then `depmod` and an initramfs rebuild. There is no real
DKMS build result for the laptop and no independent clean-room build of this
combination. It is also unknown whether the laptop CPU supports x86-64-v3; the
installer aborts if it does not (override: `GTX765M_FORCE=1`).

## Xorg
- `xorg-server 21.1.26-1.1`
- `nvidia-470xx-utils` ships `nvidia_drv.so`, the NVIDIA GLX server module and
  `10-nvidia-drm-outputclass.conf`. That OutputClass matches `nvidia-drm` and
  selects the NVIDIA Xorg driver. No static `/etc/X11/xorg.conf` forcing a
  single-GPU layout is written.

Xorg compatibility: NOT YET TESTED ON TARGET. The bundle does not prove ABI
compatibility between `nvidia_drv.so` 470.256.02 and Xorg 21.1.26, nor an Xorg
start on the GTX 765M. Package metadata declares the `xorg-server` dependency.
ArchWiki warns that legacy Kepler 470xx is unsupported and may not support the
current Xorg (https://wiki.archlinux.org/title/NVIDIA). Per the new goal, this is
tested as a controlled deployment on the laptop. The installer checks
DKMS/modules before suggesting a reboot; the reboot is the real Xorg/display test.

## XFCE
The set includes the core desktop packages:

- `xfce4-session 4.20.4-1.1`
- `xfce4-panel 4.20.8-1.1`
- `xfce4-settings 4.20.5-1.1`
- `xfdesktop 4.20.2-1.1`
- `xfwm4 4.20.0-2.1`
- `thunar 4.20.10-1.1`
- `xfce4-terminal 1.2.0-1.1`

Their XFCE libraries/dependencies are in the offline repository and the session
entry is `xfce.desktop` under `/usr/share/xsessions/` — an X11 session. Neither
Plasma nor Wayland is selected by the bundle. Runtime is not yet tested.

## Login Manager
LightDM `1:1.33.1-1.1` with `lightdm-gtk-greeter 1:2.0.9-2.1`. The installer's
drop-in selects `user-session=xfce` and disables SDDM / Plasma Login Manager
services. SDDM is not an explicit install target. Successful greeter/login cannot
be confirmed statically.

## Dependency status
PASS — for the packaged offline repository. The repository holds 359 archives and
matching signatures. In the earlier verified run, the offline pacman resolver
solved all 359 entries from the local repository with no URL outside the USB.
`.PKGINFO` files declare dependencies and conflicts. This does not prove
compatibility with the laptop's already-installed package state or runtime
success.

### Dependency graph (summary)

```text
NVIDIA 470xx DKMS ── dkms 3.5.1 ── compiler/build dependencies
        ├──────────── nvidia-470xx-utils 470.256.02 ── xorg-server + libglvnd + egl-wayland
        ├──────────── linux-cachyos-lts 6.18.67 + matching headers
        ├──────────── nvidia-470xx-settings ── GTK3 + libxnvctrl-470xx
        ├──────────── OpenCL 470xx
        └──────────── 32-bit utils/OpenCL 470xx

LightDM + GTK greeter ── Xorg ── xorg-server-common / input / X libraries
XFCE session ── xfwm4 + panel + desktop + settings + Thunar + terminal
             └── GTK / libxfce4* / xfconf / Xorg session dependencies
Mesa + libglvnd + EGL-Wayland ── shared graphics/dispatch dependencies
```

The 470xx packages declare conflicts with newer `nvidia-utils`, `nvidia-dkms`,
`nvidia-settings`, `opencl-nvidia`, `lib32-*` and `libxnvctrl` — expected mutually
exclusive driver stacks. pacman must resolve the transition as a normal
transaction. The installer uses no `pacman -Rdd` and no forced removal.
`egl-wayland` is a dependency of `nvidia-470xx-utils` and must not be removed.

## Package classification

- Direct install targets: 470xx driver stack, CachyOS LTS + headers, Xorg, core
  XFCE, LightDM + GTK greeter.
- Required dependencies: DKMS/toolchain/kernel build deps, Xorg/GTK/XFCE
  libraries, Mesa/libglvnd/EGL dispatch and the rest resolved by the local repo.
- Optional: NVIDIA settings, OpenCL, 32-bit NVIDIA utilities/OpenCL — not needed
  to reach the XFCE login but explicit installer targets.
- NVIDIA open/newer stack: no `nvidia-open*` or newer proprietary driver is a
  member of the 359-package bundle. The installer reports already-installed
  nvidia packages before the change.
- Non-essential: none removed from the repository purely by name; pruning would
  break the verified closure unless regenerated and re-resolved.

## Current CachyOS / black-screen intent
The bundle does not rely on `chwd`; it requests the 470xx packages explicitly from
the offline repo. The installer selects XFCE X11 / LightDM, does not install
Plasma, and does not set `nomodeset`. It does not start `kwin_wayland`. This fixes
the selected desktop path but does not prove the original black screen was caused
only by Plasma/Wayland, nor that the proprietary driver will drive the internal
panel.

## Optimus / real hardware
UNKNOWN until execution on the laptop. The build PC is not the laptop. No PCI
inventory from the laptop confirms which GPU drives the internal panel or whether
the BIOS is in hybrid/discrete mode. The installer records PCI devices and detects
an Intel display-class PCI device alongside NVIDIA, without imposing a single-GPU
Xorg configuration.

## Offline installation
PASS — dependency resolution, not end-to-end installation. Packages, signatures,
checksums and a local repo index are on the USB. The pacman resolver previously
confirmed an offline closure from the USB. No real transaction ran on a clean
CachyOS or on the laptop. The installer uses `pacman -S` against the local repo
only (no network repos), not `pacman -U` of every file. It requires a working
pacman/keyring on the laptop.

## What the installer does
Preflight for CachyOS, x86_64, x86-64-v3, GTX 765M PCI ID, Intel/NVIDIA hybrid
devices, current kernel and graphics packages, package SHA-256, and offline repo
presence. Backs up `/etc` (archive), kernel configs, package lists, display-manager
state and PCI inventory. Installs the 19 direct targets from the offline repo via a
normal transaction, sets DKMS for the LTS kernel, rebuilds initramfs, configures
LightDM (`user-session=xfce`), enables LightDM and `graphical.target`, then prints
a PASS/FAIL block. No static Xorg config and no theoretical pre-proof required.

`recovery.sh` runs from an installed TTY or via `arch-chroot` from a CachyOS Live
USB. The README describes both. The 359 package archives are unchanged.

## Correction — v2.2.0 (script/repo mismatch fixed)
The bundle as first delivered (v2.1.0) shipped the wrong scripts: `install.sh` /
`INSTALL.sh` and `recovery.sh` / `RECOVERY.sh` were byte-identical (SHA-256
`fc3318…`) to the older **Plasma** version, while the offline repository
(359 packages) and README were for **XFCE + LightDM**. As shipped, `INSTALL.sh`
would request `plasma-x11-session` / `kwin-x11` (not in the repo) and would not
install XFCE or LightDM at all.

In v2.2.0 the scripts were rewritten to match the real repository:

- Install the 19 direct targets (470xx, LTS+headers, Xorg, XFCE, LightDM) via
  `pacman -S` from the local repo (`offline.db`, `Server=file://…`).
- LightDM drop-in `user-session=xfce`; enable LightDM; disable
  SDDM/plasmalogin/gdm; `graphical.target`.
- DKMS build for the LTS kernel, module check, `mkinitcpio -P`.
- SHA-256 verification of all 359 archives before any change (passes: 718/718 OK
  — 359 archives + 359 signatures).
- No `pacman -Rdd`, no static `xorg.conf`, no permanent `nomodeset`, no
  partition/EFI/Btrfs changes.

Verified: 359/359 checksums OK and all 19 targets exist in `offline.db` and as
files. The 359 binary packages were not changed.

## Final verdict
# CONTROLLED RESCUE EXPERIMENT — READY FOR TARGET PREFLIGHT

The offline repository, signatures and dependency closure pass the build-side
checks. The bundle is designed to run the real compatibility test: target hardware
detection, backup, a normal pacman transaction, DKMS/module/initramfs checks, then
a reboot for display verification. Display compatibility remains experimental and
is not guaranteed. If any preflight or post-install check fails, do not reboot.

The single install command, from the USB directory in a CachyOS TTY, is:

```bash
sudo bash ./INSTALL.sh
```

If all checks pass and the test succeeds, the expected result is a LightDM greeter
and an XFCE/X11 login on the CachyOS LTS kernel with the 470xx DKMS module. If a
DKMS/post-install check fails, the script stops and prints FAIL — do not reboot.
Keep `/var/log/gtx765m-cachyos-install.log`, `/var/log/gtx765m-cachyos-recovery.log`
(if recovery ran), `/root/gtx765m-cachyos-backup-TIMESTAMP/`, and after a failed
graphical boot the journal/Xorg logs (`journalctl -b`, `/var/log/Xorg.0.log` if
present, and `~/.local/share/xorg/Xorg.0.log` if present).
