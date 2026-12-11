#!/usr/bin/env bash
# Unit test for module_present() from install.sh.
# Verifies detection of both plain .ko and CachyOS-compressed .ko.zst modules,
# and that a missing module is correctly reported as absent.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"

# Sourcing install.sh runs only definitions + readonly setup (main is guarded).
# shellcheck source=/dev/null
source "$root/install.sh"

fail=0
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/updates/dkms"

assert(){
    local desc="$1" expect="$2"; shift 2
    if "$@"; then local got=0; else local got=1; fi
    if [[ "$got" == "$expect" ]]; then
        echo "PASS: $desc"
    else
        echo "FAIL: $desc (expected exit $expect, got $got)"
        fail=$((fail+1))
    fi
}

# 1) plain .ko (classic layout) is detected
touch "$tmp/updates/dkms/nvidia.ko"
assert "plain nvidia.ko present" 0 module_present "$tmp" nvidia.ko

# 2) compressed .ko.zst (CachyOS) is detected for the same logical name
touch "$tmp/updates/dkms/nvidia-drm.ko.zst"
assert "compressed nvidia-drm.ko.zst present" 0 module_present "$tmp" nvidia-drm.ko

# 3) a genuinely missing module is reported absent (no false positive)
assert "missing nvidia-uvm.ko absent" 1 module_present "$tmp" nvidia-uvm.ko

# 4) non-existent directory is handled safely
assert "non-existent dir absent" 1 module_present "$tmp/does-not-exist" nvidia.ko

echo "---"
if (( fail == 0 )); then
    echo "ALL TESTS PASSED"
else
    echo "$fail TEST(S) FAILED"
    exit 1
fi
