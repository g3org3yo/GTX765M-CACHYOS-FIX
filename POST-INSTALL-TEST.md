# Post-Install Test

Run these checks **after** the installer finishes and you reboot into the
graphical session. Expected values are from the proven GTX 765M rescue.

## 1. Kernel

```bash
uname -r
```

Expected (tested machine): `7.3.8-1-cachyos`.
The LTS kernel (`6.18.67-1-cachyos-lts`) is also installed; booting either is fine
as long as the modules are built for it.

## 2. Session is X11 (not Wayland)

```bash
echo "$XDG_SESSION_TYPE"
```

Expected: `x11`.

Also confirm the XFCE session file exists:

```bash
ls /usr/share/xsessions/xfce.desktop
```

## 3. NVIDIA driver and GPU

```bash
nvidia-smi
```

Expected highlights:

```
| NVIDIA-SMI 470.256.02   Driver Version: 470.256.02   CUDA Version: 11.4 |
|   0  GeForce GTX 765M   ...   00000000:01:00.0   ...                   |
```

The exact temperature and memory numbers vary; the key facts are driver
`470.256.02`, GPU `GeForce GTX 765M`, and a non-zero memory allocation when the
desktop is running.

## 4. Kernel modules loaded

```bash
lsmod | grep -E '^nvidia'
```

Expected: `nvidia`, `nvidia_drm`, `nvidia_modeset`, `nvidia_uvm` present.

On CachyOS the module files on disk are compressed:

```bash
ls /usr/lib/modules/"$(uname -r)"/updates/dkms/ | grep nvidia
```

Expected: `nvidia.ko.zst`, `nvidia-drm.ko.zst`, `nvidia-modeset.ko.zst`,
`nvidia-uvm.ko.zst` (and possibly `nvidia-peermem.ko.zst`,
`nvidia-wmi-ec-backlight.ko.zst`). The installer accepts both `.ko` and `.ko.zst`
as of 2.3.0.

## 5. DKMS

```bash
dkms status
```

Expected: `nvidia/470.256.02` listed as `installed` for each installed kernel
(e.g. both `6.18.67-1-cachyos-lts` and `7.3.8-1-cachyos`).

## 6. Display manager and default target

```bash
systemctl status lightdm --no-pager
systemctl get-default
```

Expected: LightDM active (running); default target `graphical.target`.

## 7. Confirm no permanent nomodeset

```bash
grep -R nomodeset /etc/default/grub /boot/loader/entries 2>/dev/null
```

Expected: no permanent `nomodeset` entry. The working configuration does not need
it. If you added it temporarily while troubleshooting, remove it.

## 8. Logs and backup

```bash
ls -d /root/gtx765m-cachyos-backup-*
tail -n 50 /var/log/gtx765m-cachyos-install.log
```

Example backup from the hardware test:
`/root/gtx765m-cachyos-backup-20261211-090225`.

## Troubleshooting

- **Black screen again**: switch to a TTY (`Ctrl+Alt+F3`), run
  `sudo bash ./RECOVERY.sh` from the USB, and collect `journalctl -b` and
  `/var/log/Xorg.0.log`.
- **`nvidia-smi` fails but desktop works**: the session may be software-rendered.
  Check `lsmod | grep nvidia` and `dkms status`; rebuild with `dkms autoinstall`
  and `mkinitcpio -P`.
- **Validation says FAIL but modules exist**: confirm they are `.ko.zst`. On
  2.3.0+ this is handled; on older scripts it was a false negative.
- **Do not** add permanent `nomodeset` as a fix; it did not solve the original
  black screen.
