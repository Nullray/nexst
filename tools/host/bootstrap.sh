#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
q="$root/qemu-mount"
ref=b3657c69821e3f04375fbf0109a3d6b45b7032f8
if [[ ! -e "$q" ]]; then
    git clone --single-branch --branch nm37/sdp-timed --no-checkout https://github.com/Nullray/qemu.git "$q"
    git -C "$q" checkout --detach "$ref"
fi
if [[ $(git -C "$q" rev-parse HEAD) != "$ref" ]]; then
    echo "Expected Nullray/qemu nm37/sdp-timed at $ref. Existing checkout left untouched." >&2
    exit 1
fi
