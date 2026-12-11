# Real-Hardware Test Results

**Date:** 2026-12-11
**Result:** SUCCESS — the rescue bundle installed and booted a working graphical
desktop on the target laptop.

This document records the first complete end-to-end test on real hardware. It is
written to distinguish **values captured from the actual run** from **recommended
generic procedure**.

## Target

| Item | Value |
|---|---|
| Machine | ASUS ROG laptop (personal identifier omitted) |
| GPU | NVIDIA GeForce GTX 765M, Kepler/GK106M, ~2 GB |
| PCI ID | `10de:11e2` |
| GPU bus | `00000000:01:00.0` |
| OS | CachyOS (already installed) |
| Other OS | Windows also installed and working before/after the rescue (dual-boot intact) |

## Problem being solved

The laptop booted CachyOS to a **black screen** when trying to start a modern
KDE Plasma/Wayland session. The journal showed a KWin Wayland failure/core dump.
The current CachyOS repositories did not provide `plasma-x11-session` or
`kwin-x11` (`pacman -S plasma-x11-session kwin-x11 xorg-server` returned
target-not-found for the first two; `xorg-server` was already current). The
decision was to rescue with XFCE/X11 instead of Plasma.

## Pre-hardware validation (bundle build)

Performed on the build machine before the USB test:

| Check | Result |
|---|---|
| Package SHA-256 (archives + signatures) | 718 / 718 OK |
| Direct install targets present | 19 / 19 |
| Bundle root integrity | 739 / 739 OK |
| Shell syntax (`bash -n`) | OK |

## Test flow (as executed)

> Values marked **[verified]** were captured from the run. The exact `mount`
> command was not recorded, so only the resulting device and mount point are
> asserted; the mount steps below are the recommended generic procedure.

1. Booted the target laptop into its existing CachyOS installation.
2. Entered a TTY/root environment.
3. Identified the USB block device: **`/dev/sdd1`** **[verified]**
   (USB: "Ultra USB 3.0", ~114.6 GB).
4. Mounted it at **`/mnt/usb`** **[verified]** (generic procedure:
   `lsblk -f` → `sudo mount /dev/sdXN /mnt/usb`).
5. Confirmed the bundle at **`/mnt/usb/GTX765M-CACHYOS-FIX`** **[verified]**.
6. Entered the directory and ran:
   ```bash
   cd /mnt/usb/GTX765M-CACHYOS-FIX
   bash ./INSTALL.sh
   ```
   **[verified]**
7. The installer configured the NVIDIA 470xx stack, kernel components, Xorg,
   XFCE and LightDM.
8. The installer's own validation printed `Validation finished with 4 problem(s)`
   even though the driver was working — this was the `.ko` vs `.ko.zst` false
   negative (see below).
9. Rebooted the laptop.
10. The graphical desktop loaded; XFCE was running on X11.
11. Confirmed NVIDIA was loaded via `nvidia-smi`.
12. Confirmed kernel and DKMS state.

## Post-reboot results

| Check | Command | Result |
|---|---|---|
| Kernel | `uname -r` | **`7.3.8-1-cachyos`** **[verified]** |
| Session type | `echo $XDG_SESSION_TYPE` | **`x11`** **[verified]** |
| Desktop | (observation) | **XFCE running** **[verified]** |
| Display manager | (observation) | **LightDM login** **[verified]** |
| GPU / driver | `nvidia-smi` | **GeForce GTX 765M, driver 470.256.02, CUDA 11.4** **[verified]** |
| GPU bus | `nvidia-smi` | `00000000:01:00.0` **[verified]** |
| GPU temp | `nvidia-smi` | ~46 °C **[verified]** |
| GPU memory | `nvidia-smi` | ~61 MiB / 1998 MiB, no processes **[verified]** |

**Important:** the successful boot used the **normal CachyOS kernel
`7.3.8-1-cachyos`**, not the LTS kernel. The LTS kernel (`6.18.67-1-cachyos-lts`)
was also installed and DKMS-built, but the display proof is on the normal kernel.

## DKMS status

`dkms status` reported the NVIDIA module built for **both** kernels:

```
nvidia/470.256.02, 6.18.67-1-cachyos-lts: installed
nvidia/470.256.02, 7.3.8-1-cachyos:       installed
```

(Also present: `broadcom-wl/6.30.223.271` for both kernels — unrelated to this
rescue.)

## Backup produced by the installer

```
/root/gtx765m-cachyos-backup-20261211-090225
```

Not copied into git. Kept on the machine for rollback/diagnosis.

## The `.ko` vs `.ko.zst` validation bug

During validation the installer reported four problems although the system was
functioning. Root cause: the check looked for exact module filenames
(`nvidia.ko`, `nvidia-drm.ko`, `nvidia-modeset.ko`, `nvidia-uvm.ko`), but CachyOS
stores DKMS modules **compressed** with zstd:

```
/usr/lib/modules/6.18.67-1-cachyos-lts/updates/dkms/nvidia.ko.zst
/usr/lib/modules/6.18.67-1-cachyos-lts/updates/dkms/nvidia-drm.ko.zst
/usr/lib/modules/6.18.67-1-cachyos-lts/updates/dkms/nvidia-modeset.ko.zst
/usr/lib/modules/6.18.67-1-cachyos-lts/updates/dkms/nvidia-uvm.ko.zst
/usr/lib/modules/6.18.67-1-cachyos-lts/updates/dkms/nvidia-peermem.ko.zst
/usr/lib/modules/6.18.67-1-cachyos-lts/updates/dkms/nvidia-wmi-ec-backlight.ko.zst
```

The modules were installed and loading; the validation was a **false negative**.
Fixed in 2.3.0 (see `CHANGELOG.md`): `module_present()` accepts `.ko` or
`.ko.zst`, and validation now covers the running kernel as well as the LTS kernel.

## Verified chain

```
USB rescue bundle
  -> offline package installation
  -> NVIDIA 470xx DKMS
  -> Xorg
  -> XFCE
  -> LightDM
  -> reboot
  -> graphical login
  -> X11 session
  -> NVIDIA 470.256.02 loaded
  -> GTX 765M detected by nvidia-smi
```

This is no longer theoretical. It is a successful real-hardware rescue on the
target laptop.

## Verified vs not verified

| Claim | Status |
|---|---|
| GTX 765M detected, driver 470.256.02 loaded | Verified on target |
| X11 session + XFCE desktop + LightDM login | Verified on target |
| DKMS built for LTS and normal kernel | Verified on target |
| Offline install from USB | Verified on target |
| Works on other GTX 765M revisions / Optimus wirings | Not verified (single unit) |
| Permanent `nomodeset` not required | Verified (working config has none) |
