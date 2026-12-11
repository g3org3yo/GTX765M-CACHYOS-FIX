# Changelog

All notable changes to GTX765M-CACHYOS-FIX. Format based on Keep a Changelog.

## [2.3.0] - 2026-12-11

### Added
- `CHANGELOG.md`, `RESCUE-TEST-RESULTS.md`, `POST-INSTALL-TEST.md`.
- `tests/test_module_present.sh`: unit test for `.ko` / `.ko.zst` module detection.
- Source-guard at the end of `INSTALL.sh` so `module_present()` can be unit-tested
  by sourcing the script without running `main`.
- Documentation of the successful real-hardware test (2026-12-11).

### Fixed
- **Validation false negative (`.ko` vs `.ko.zst`)**: CachyOS stores DKMS modules
  compressed as `.ko.zst`, but validation checked only for `.ko`, producing
  `Validation finished with 4 problem(s)` on a working system. A
  `module_present()` helper now accepts both `name.ko` and `name.ko.zst`; it is
  used by the DKMS step and by final validation.
- **DKMS/validation now cover the running kernel and the LTS kernel**, not LTS
  only. On the tested machine the normal kernel (`7.3.8-1-cachyos`) was the one
  that booted, while the LTS kernel was also built.
- **PCI ID**: preflight accepts the tested `10de:11e2` (plus legacy `11dd`/`11e1`)
  instead of only `11dd`.

### Changed
- `INSTALL.sh` header/version to `2.3.0-xfce-x11-experimental`.
- `recovery.sh` version to `2.3.0-xfce-x11-experimental`.
- README/README.txt updated with the proven hardware result, expected `nvidia-smi`
  / `uname -r` / `XDG_SESSION_TYPE` output, the `.ko.zst` note, generic USB mount
  procedure, and the binaries-not-in-git licensing note.
- `VERSION.txt` records `Status: PROVEN ON REAL HARDWARE (2026-12-11)`.

## [2.2.0] - 2026-12-10

### Fixed
- **Script/repo mismatch**: the bundle shipped `INSTALL.sh`/`install.sh` and
  `RECOVERY.sh`/`recovery.sh` byte-identical to an older **Plasma** version while
  the offline repository (359 packages) and README targeted **XFCE + LightDM**.
  The installer would have requested `plasma-x11-session`/`kwin-x11` (not present)
  and never installed XFCE/LightDM. Scripts were rewritten to match the repo.

### Added
- Offline-repo install of the 19 direct targets via `pacman -S`
  (`Server=file://…`, no network repos).
- SHA-256 verification of all 359 archives before any change.
- LightDM `user-session=xfce`, disable SDDM/plasmalogin/gdm, `graphical.target`.
- DKMS build + initramfs rebuild; PASS/FAIL validation block.

## [2.1.0] - 2026-12-10

### Added
- XFCE 4.20 / LightDM offline package set (359 archives + signatures + repo index)
  replacing the earlier Plasma-oriented package set.
- `AUDIT-REPORT.md`, `LOCAL-REPO.txt`, `packages/MANIFEST.txt`.

### Notes
- The shipped scripts at this version were still the older Plasma ones; corrected
  in 2.2.0.
