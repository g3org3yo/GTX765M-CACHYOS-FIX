# GTX765M-CACHYOS-FIX

[![release](https://img.shields.io/github/v/release/g3org3yo/GTX765M-CACHYOS-FIX?label=download)](https://github.com/g3org3yo/GTX765M-CACHYOS-FIX/releases/latest)

Offline **rescue installer** for an old laptop whose NVIDIA **GeForce GTX 765M**
(Kepler / GK106M, PCI `10de:11e2`) cannot start a modern KDE Plasma/Wayland
session on CachyOS — it boots to a black screen.

The bundle installs a **proven** legacy stack from a self-contained offline package
repository on a USB stick:

```
GTX 765M (Kepler)
  -> NVIDIA 470xx (470.256.02)
  -> CachyOS kernel (LTS + running kernel)
  -> Xorg (X11)
  -> XFCE
  -> LightDM
```

No Plasma, no Wayland, no permanent `nomodeset`.

> **Status: proven on real hardware (2026-12-11).** Installed from USB on the
> target ASUS ROG GTX 765M laptop, rebooted, and reached the XFCE/X11 desktop with
> the NVIDIA 470.256.02 module loaded (`nvidia-smi` confirmed). See
> [`RESCUE-TEST-RESULTS.md`](RESCUE-TEST-RESULTS.md) and
> [`POST-INSTALL-TEST.md`](POST-INSTALL-TEST.md).

## Proven configuration

| Item | Value |
|---|---|
| GPU | NVIDIA GeForce GTX 765M, Kepler/GK106M, ~2 GB |
| PCI ID (tested) | `10de:11e2` (bus `0000:01:00.0`) |
| Driver | `nvidia-470xx-dkms` `470.256.02-22` |
| CUDA (reported by driver) | 11.4 |
| Kernels | `linux-cachyos-lts 6.18.67-1`; booted/tested on `7.3.8-1-cachyos` |
| DKMS | `nvidia/470.256.02` built for both kernels |
| Session | Xorg / X11 (`XDG_SESSION_TYPE=x11`) |
| Desktop | XFCE 4.20 |
| Display manager | LightDM + `lightdm-gtk-greeter` |

## Why 470xx, XFCE and X11

- The GTX 765M is Kepler; **NVIDIA 470xx is the last proprietary branch** that
  supports it. Newer drivers do not. This project does not target a newer branch.
- Modern **Plasma/Wayland is not a usable rescue target** on this GPU: the journal
  showed a KWin Wayland failure/core dump, and the current CachyOS repositories no
  longer ship `plasma-x11-session` or `kwin-x11` (`pacman -S` returns
  target-not-found).
- **XFCE + X11** has far fewer X11 assumptions and works with 470xx (which has no
  GBM/Wayland path). It is the stable legacy-GPU rescue desktop.
- `nomodeset` was tested during troubleshooting and did **not** solve the black
  screen. The working configuration does not depend on it. Do **not** add a
  permanent `nomodeset` unless you are actively troubleshooting something else.

## Repository layout

```
INSTALL.sh / install.sh      # main installer (XFCE/X11 rescue)
RECOVERY.sh / recovery.sh    # text-console / rollback recovery
config/90-gtx765m-xfce.conf  # LightDM drop-in: user-session=xfce
packages/MANIFEST.txt        # 359 packages: name|version|arch|role|...
packages/SHA256SUMS          # checksums for archives + signatures
packages/offline.db(.files)  # repo-add index; pacman -S source
tests/test_module_present.sh # unit test for .ko / .ko.zst detection
CHANGELOG.md                 # version history
RESCUE-TEST-RESULTS.md       # the real-hardware test record
POST-INSTALL-TEST.md         # verification commands and expected output
```

The **359 binary packages and their signatures are not stored in git** (size).
They live on the physical USB bundle. See [Offline packages & licensing](#offline-packages--licensing).

## Quick start

### 1. Prepare the USB
Copy this directory (with `packages/` populated by the binary archives) to a USB
stick. The USB must contain `GTX765M-CACHYOS-FIX/` at its root.

### 2. Boot the existing CachyOS to a TTY
This is **not** an OS installer. Boot the already-installed CachyOS and switch to
a text console (`Ctrl+Alt+F3`) if needed.

### 3. Find and mount the USB
The tested run used `/dev/sdd1` mounted at `/mnt/usb`; the exact mount command was
not recorded, so the following is the recommended **generic** procedure (device
letters and partition numbers vary):

```bash
lsblk -f                      # identify the USB by label/size
sudo mkdir -p /mnt/usb
sudo mount /dev/sdXN /mnt/usb # replace sdXN with your USB partition
ls /mnt/usb/GTX765M-CACHYOS-FIX
```

### 4. Run the installer
```bash
cd /mnt/usb/GTX765M-CACHYOS-FIX
sudo bash ./INSTALL.sh
```

Read any pacman conflict prompt and approve the NVIDIA replacement transaction
(e.g. `nvidia-utils -> nvidia-470xx-utils`). The installer uses a normal
transaction and never uses `pacman -Rdd` or forced removal.

### 5. Reboot
Reboot and select **CachyOS LTS** (or your normal kernel) in GRUB.

### 6. Verify
See [`POST-INSTALL-TEST.md`](POST-INSTALL-TEST.md). In short:

```bash
uname -r                 # e.g. 7.3.8-1-cachyos
echo $XDG_SESSION_TYPE   # x11
nvidia-smi               # Driver 470.256.02, GeForce GTX 765M
dkms status              # nvidia/470.256.02 for installed kernels
```

## What the installer does

1. **Preflight**: CachyOS/Arch, x86_64, x86-64-v3 CPU flags, GTX 765M PCI ID
   (`10de:11e2`, also `11dd`/`11e1`), Intel/NVIDIA hybrid detection, current
   kernel and packages, offline repo presence.
2. **Backup** to `/root/gtx765m-cachyos-backup-<timestamp>/`: compressed `/etc`,
   kernel configs, `pacman -Q` lists, display-manager state, PCI inventory.
3. **Verify** all 359 package SHA-256 checksums; abort on any mismatch.
4. **Install** the 19 direct targets from the offline repo (`pacman -S`, no `-Rdd`).
5. **DKMS**: `dkms autoinstall` for installed kernels; verify `nvidia.ko`,
   `nvidia-drm.ko`, `nvidia-modeset.ko`, `nvidia-uvm.ko` (accepts `.ko` and
   `.ko.zst`); `mkinitcpio -P`.
6. **Desktop**: LightDM `user-session=xfce`, disable SDDM/plasmalogin/gdm,
   `graphical.target`.
7. **Validate** and print a PASS/FAIL block.

It does **not** write a static single-GPU `xorg.conf`, set `nomodeset`, edit
partitions, change Btrfs layout, or modify EFI/bootloader files.

## The `.ko` vs `.ko.zst` validation bug (fixed in 2.3.0)

The first hardware run installed a fully working system but the installer reported
`Validation finished with 4 problem(s)`. Cause: the validation looked for
`nvidia.ko`, `nvidia-drm.ko`, `nvidia-modeset.ko`, `nvidia-uvm.ko` by exact name,
but CachyOS ships DKMS modules **compressed** as `.ko.zst`
(e.g. `/usr/lib/modules/<kver>/updates/dkms/nvidia.ko.zst`). The modules were
present and loading; the check produced a **false negative**.

Fix (2.3.0): a `module_present()` helper accepts both `name.ko` and `name.ko.zst`,
and is used by both the DKMS step and the final validation. Validation is also run
against the **running kernel and the LTS kernel**, not LTS only. A unit test
(`tests/test_module_present.sh`) covers plain `.ko`, compressed `.ko.zst`, a
missing module, and a nonexistent directory.

## Nomodeset

Do not add permanent `nomodeset`. It did not fix the black screen and the proven
configuration (470xx + X11 + XFCE) does not need it. Use it only as a temporary,
explicit troubleshooting step and remove it afterwards.

## Backup behavior

Each run creates `/root/gtx765m-cachyos-backup-<timestamp>/` before changing
packages (example from the hardware test:
`/root/gtx765m-cachyos-backup-20261211-090225`). It is **not** copied into git.
Keep it on the machine for rollback/diagnosis.

## Offline packages & licensing

- The 359 `.pkg.tar.zst` archives and `.sig` files are **not** committed to git.
  They are produced/pinned per `packages/MANIFEST.txt` and shipped on the USB.
- If you rebuild the bundle, fetch the **exact pinned versions** and regenerate the
  repo index, then re-run the checksum step:

  ```bash
  cd packages
  repo-add offline.db.tar.gz *.pkg.tar.zst
  sha256sum *.pkg.tar.zst *.sig > SHA256SUMS
  ln -sf offline.db.tar.gz offline.db
  ln -sf offline.files.tar.gz offline.files
  ```

- The binary packages remain under **their own upstream licenses** (CachyOS/Arch
  and upstream projects). This repository's MIT license covers the scripts and
  documentation only. **Do not redistribute the binary packages** unless their
  licenses clearly permit it; obtain them from their official sources.

## Recovery

From the installed system's text console (`Ctrl+Alt+F3`):

```bash
sudo bash ./RECOVERY.sh
```

From a CachyOS Live USB (mount the existing root with its Btrfs subvolumes — do
not format — and copy `RECOVERY.sh` to `/mnt/root/`):

```bash
arch-chroot /mnt bash /root/RECOVERY.sh --offline
```

## Limitations

- Verified on **one** GTX 765M laptop (`10de:11e2`). Other Kepler variants or
  Optimus wirings may behave differently.
- The included CachyOS packages are `x86_64_v3`; the installer stops if the CPU
  lacks v3 flags (override: `GTX765M_FORCE=1`).
- The offline repo uses `SigLevel=TrustAll` so a rescue system never dead-ends on a
  missing keyring entry. SHA-256 integrity is still enforced.
- Do not reboot after a DKMS/module/initramfs failure; collect
  `/var/log/gtx765m-cachyos-install.log`, `journalctl -b`, and `/var/log/Xorg.0.log`.

## Future work (separate from the GPU rescue)

These are deliberately **not** part of the NVIDIA installer, and the working
470xx/DKMS/kernel/Xorg/LightDM/XFCE stack must not be touched for them:

1. **Internet via USB tethering**: configure NetworkManager + the XFCE
   NetworkManager applet.
2. **Windows-11-like XFCE theme**: GTK theme, icons, font, bottom centered panel,
   Start-like menu, wallpaper, window borders, file-manager appearance.

## License

MIT — see [`LICENSE`](LICENSE). Covers scripts and documentation only; bundled
binary packages are not part of this repository.
