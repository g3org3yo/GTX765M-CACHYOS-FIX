GTX 765M CachyOS Rescue Installer — XFCE on X11
Version 2.3.0

PURPOSE
This is a controlled rescue for an existing CachyOS installation that boots to a black screen. It installs NVIDIA 470xx + CachyOS LTS + Xorg + XFCE + LightDM + X11. It does not install Plasma and does not use Wayland. This bundle has been proven on real GTX 765M hardware (see REAL-HARDWARE RESULT below).

BEFORE YOU RUN IT
1. Boot the existing CachyOS installation to a terminal/TTY. This bundle is not an OS installer.
2. Keep the USB plugged in, enter this directory, and run exactly:
   sudo bash ./INSTALL.sh
3. Before changing installed packages, the script checks CachyOS, CPU x86_64-v3 support, GTX 765M PCI ID, current kernel and installed graphics packages, package SHA-256, and the offline Pacman repository.
4. It then creates `/root/gtx765m-cachyos-backup-TIMESTAMP/`, containing a compressed `/etc` backup, kernel configuration files, installed package lists, current kernel, display-manager state, and PCI inventory.
5. Read any Pacman conflict prompt. The installer uses a normal transaction; it never uses `pacman -Rdd` or forced removal. Approve the displayed NVIDIA replacement transaction (e.g. nvidia-utils -> nvidia-470xx-utils).
6. Wait for the final status block. If any required status is FAIL, do not reboot. Review `/var/log/gtx765m-cachyos-install.log` and use `RECOVERY.sh`.
7. If all statuses are PASS, reboot and choose CachyOS LTS (or your normal kernel). Expected: LightDM greeter followed by XFCE on X11.

WHAT THE INSTALLER CHECKS
- CachyOS, x86_64 and x86-64-v3 CPU support; GTX 765M PCI ID 10de:11e2 (also accepts 10de:11dd / 10de:11e1 Kepler variants).
- Current kernel, installed NVIDIA/kernel packages, existing XFCE/Xorg/LightDM packages, and Intel/NVIDIA hybrid graphics devices.
- All 359 package SHA-256 checksums and the USB-only Pacman repository.
- NVIDIA DKMS build for the installed kernels, four kernel modules (accepts .ko and .ko.zst), initramfs, Xorg, XFCE X11 session, LightDM and the graphical default target.

WHAT IT CHANGES
- Installs the NVIDIA 470xx stack, CachyOS LTS kernel/headers, Xorg, XFCE, and LightDM from the USB repository.
- Sets LightDM's default session to XFCE and the system default target to graphical. Disables SDDM/Plasma Login Manager services.
- Detects Intel/NVIDIA hybrid PCI devices and records the inventory. It does not write a fixed single-GPU Xorg configuration, set `nomodeset`, edit partitions, change Btrfs layout, or modify EFI/bootloader files.
- Logs to `/var/log/gtx765m-cachyos-install.log`.

FINAL STATUS
The installer prints NVIDIA 470xx, DKMS, LTS kernel, Xorg, XFCE, and LightDM as PASS/FAIL. Reboot only if every status is PASS. A PASS means the package/module/configuration checks succeeded; the display is confirmed after reboot and login.

REAL-HARDWARE RESULT (2026-12-11)
Installed from the USB on the target ASUS ROG GTX 765M laptop, rebooted, and reached the graphical XFCE desktop on X11. `nvidia-smi` reported driver 470.256.02 (CUDA 11.4); the booted kernel was 7.3.8-1-cachyos and the LTS kernel was also installed and DKMS-built. The display path is no longer theoretical.

VERIFICATION AFTER REBOOT
   uname -r                 # e.g. 7.3.8-1-cachyos
   echo $XDG_SESSION_TYPE   # x11
   nvidia-smi               # Driver 470.256.02, GTX 765M
   dkms status              # nvidia/470.256.02 for installed kernels

RECOVERY
If the graphical login fails, switch to a text console with Ctrl+Alt+F3 and run:
   sudo bash ./RECOVERY.sh
Recovery sets a text-console default, restores the previous LightDM drop-in and recorded display-manager enable states, and attempts a non-forced rollback using saved NVIDIA package archives. The full pre-change `/etc` archive and kernel configs remain under the backup directory.

From a CachyOS Live USB, mount the existing CachyOS root at `/mnt` using its existing Btrfs/subvolume layout (do not format), copy `RECOVERY.sh` to `/mnt/root/RECOVERY.sh`, then run:
   arch-chroot /mnt bash /root/RECOVERY.sh --offline
The recovery script reads the backup pointer inside the installed system.

PACKAGE SET
`packages/` contains 359 archives and a local repository index. `packages/MANIFEST.txt` lists package metadata. `packages/SHA256SUMS` verifies all package archives and detached signatures. `INSTALL.sh` verifies SHA-256 before the transaction; the offline repo uses SigLevel=TrustAll to avoid keyring dead-ends on a rescue system. The 359 binary packages are NOT in git; they live on the USB bundle.

LIMITS
- NVIDIA 470xx is the legacy Kepler branch. The bundle cannot predict display output on every GTX 765M unit; it was verified on one target laptop.
- The included CachyOS packages use x86_64-v3. The script stops if the CPU does not support it (override: GTX765M_FORCE=1).
- Do not reboot after a DKMS/module/initramfs validation failure. Preserve the log and backup for diagnosis.
- Do not add permanent `nomodeset`: the working configuration does not need it. Use it only as a temporary troubleshooting step.
