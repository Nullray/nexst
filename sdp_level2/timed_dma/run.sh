#!/bin/bash
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
root=$PWD
exec 9>"$HOME/.sdp-nm37-132.lock"
flock -n 9 || { echo 'NM37 busy';exit 1; }
sha256sum -c software.sha256 hardware.sha256 --quiet
/usr/bin/python3 -I control.py inspect
if [[ ${1:-} == inspect ]];then exit;fi
[[ ${1:-run} == run ]] || exit 2
boots=1
if [[ $(cat mode) == timed ]];then boots=3;fi
for ((boot=1;boot<=boots;boot++));do
(
echo "Boot $boot/$boots"
out="$root/results/$(date -u +%Y%m%dT%H%M%SZ)-$$"
mkdir -p "$out"
cd "$out"
exec > >(tee run.log) 2>&1
trap 'rc=$?; echo "$rc" >exit; echo "exit=$rc $out/run.log"' EXIT
cp "$root"/{hardware.sha256,software.sha256,timing.txt,mode} .
echo "$out"
echo "NM37 $(cat mode) / P4510 read only / one Linux boot"
sudo /usr/bin/python3 -I -u "$root/control.py" 30 2>&1 | tee console.log
python3 -I "$root/check.py" "$out"
)
done
