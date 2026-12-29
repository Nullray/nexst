#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
q="$root/qemu-mount"
ref=84d2c6f2ddf19bda0d0ab5f5fc04c06c7088ecfc
if [[ ! -e "$q" ]]; then
    git clone --single-branch --branch nm37/sdp-untimed --no-checkout https://github.com/Nullray/qemu.git "$q"
    git -C "$q" checkout --detach "$ref"
fi
if [[ $(git -C "$q" rev-parse HEAD) != "$ref" ]]; then
    echo "Expected Nullray/qemu nm37/sdp-untimed at $ref. Existing checkout left untouched." >&2
    exit 1
fi
