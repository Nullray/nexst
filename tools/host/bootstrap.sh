#!/usr/bin/env bash
set -euo pipefail
repo_root=$(cd "$(dirname "$0")/../.." && pwd)
qemu_root="$repo_root/qemu-mount"
baseline=6a30be82ace2bb045fc75ab1a8815e8f56dd9ba5
previous_published=ca732b08d6fa2805c0fc81d56d295690155e3003
published=bbc8bbb7c1c7a2963a7e274f0ba1ad0df2e7c916
if [[ ! -d "$qemu_root/.git" ]]; then
    git clone --no-checkout https://github.com/Nullray/qemu.git "$qemu_root"
    git -C "$qemu_root" checkout --detach "$published"
fi
current=$(git -C "$qemu_root" rev-parse HEAD)
sync_patch="$repo_root/tools/host/patches/nm37-exit-handoff.patch"
if git -C "$qemu_root" apply --reverse --check "$sync_patch" 2>/dev/null; then
    echo "NM37 xHCI handoff and 82580 drain already installed."
    exit 0
fi
case "$current" in
    "$baseline"|"$published")
        patch_file="$repo_root/tools/host/patches/qemu-host-proxy.patch" ;;
    "$previous_published")
        patch_file="$repo_root/tools/host/patches/qemu-xhci-usb-fixes.patch" ;;
    *)
        echo "Unsupported QEMU revision; expected $published, $previous_published or baseline $baseline" >&2
        exit 1 ;;
esac
if git -C "$qemu_root" apply --reverse --check "$patch_file" 2>/dev/null; then
    echo "Nanhu-G xHCI USB fixes are already present; no patch applied."
elif git -C "$qemu_root" apply --check "$patch_file" 2>/dev/null; then
    git -C "$qemu_root" apply "$patch_file"
else
    echo "QEMU edits differ from the saved xHCI patch; inspect before applying." >&2
    exit 1
fi
git -C "$qemu_root" apply --check "$sync_patch"
git -C "$qemu_root" apply "$sync_patch"
