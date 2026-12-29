#!/bin/bash
# Called from the untimed checkout. Takes the timed source root and built timed kit.
set -euo pipefail
tools=$(cd "$(dirname "$0")" && pwd)
repo=$(realpath "$tools/../..")
sdp=$(realpath "$1")
kit=$(realpath "$2")
release=$3
[[ $release =~ ^sdp_nm37_w16/nociv-[0-9-]+$ ]] || exit 2
q="$repo/qemu-mount"
ref=84d2c6f2ddf19bda0d0ab5f5fc04c06c7088ecfc
git -C "$q" cat-file -e "$ref^{commit}"
tmp=$(mktemp -d)
echo "Preparing $release from $tmp"
cd "$tmp"
mkdir -p timed untimed/{xdma,proto,images}
( cd "$kit"; sha256sum --quiet -c software.sha256
  while read -r hash file; do cp "$file" "$tmp/timed/"; done <software.sha256
  cp software.sha256 "$tmp/timed/" )
cp "$tools"/{launch.sh,status.sh} .
cp "$tools/slot1.py" timed/
cp "$tools/slot1.py" untimed/
cp timed/{control.py,program.tcl,pci.py,device.py} untimed/
echo untimed >untimed/mode
src=$repo/shell/software/xdma_drv/XDMA/linux-kernel
cp -a "$src/include" untimed/
rsync -a --exclude='*.mod.c' --include='*.c' --include='*.h' --include=Makefile --exclude='*' "$src/xdma/" untimed/xdma/
python3 "$tools/isolate_driver.py" untimed/xdma
cp "$repo"/tools/proto/*.{cc,h} untimed/proto/
cp "$sdp/build/linux/images/bootrom.bin" untimed/images/
( cd "$sdp"; python3 linux/tools/image.py native "$tmp/untimed" )
sed -e 's/xdma\[0-9\]/nm37dma[0-9]/g' -e "s|source/'qemu-mount/pc-bios'|source/'pc-bios'|" "$sdp/linux/tools/native.py" >untimed/native.py
mkdir src
git -C "$q" archive "$ref" | tar -C src -xf -
for sub in keycodemapdb berkeley-testfloat-3 berkeley-softfloat-3; do
    rsync -a --exclude=.git "$q/subprojects/$sub" src/subprojects/
done
remote=(ssh -p 2222 -o BatchMode=yes -o IdentitiesOnly=yes -i "$HOME/.ssh/id_rsa_132" yanjiarun@10.128.157.132)
"${remote[@]}" "set -e; test \$(hostname) = debian-qdma-dev; umask 077; mkdir $release"
tar czf - . | "${remote[@]}" "cd $release && tar xzf -"
"${remote[@]}" "cd $release && bash -se" <<'REMOTE'
set -eu
chmod 700 launch.sh status.sh
mkdir logs build
( cd build; ../src/configure --target-list=x86_64-softmmu --enable-rdma --disable-docs --disable-download --disable-rust --disable-werror >../logs/configure.log 2>&1
  ninja -j12 qemu-system-x86_64 >../logs/qemu.log 2>&1 )
cp build/qemu-system-x86_64 untimed/
cp -a src/pc-bios untimed/
( cd untimed
  (cd proto; g++ -O2 main.cc devmem.cc sighandler.cc uart.cc -o pcie-util)
  make -C xdma -j6 >../logs/driver.log 2>&1
  modinfo -F vermagic xdma/nm37dma.ko | grep -F "$(uname -r) "
  sha256sum qemu-system-x86_64 xdma/nm37dma.ko images/bootrom.bin linux.bin proto/pcie-util native.py control.py pci.py device.py program.tcl mode >software.sha256
  find pc-bios -type f -print0 |sort -z|xargs -0 sha256sum >>software.sha256 )
for mode in timed untimed;do
    (cd "$mode"; sha256sum slot1.py ../launch.sh >runtime.sha256; sha256sum --quiet -c software.sha256 runtime.sha256)
done
bash status.sh
REMOTE
