#!/usr/bin/env bash
# Publish only complete, production VU37P images into a prepared, isolated release.
set -euo pipefail
kind=$1
release=$2
[[ $release =~ ^sdp_nm37_w16/nociv-[0-9-]+$ ]] || exit 2
case "$kind" in
    timed) dir=bit-timed; donefile=$dir.after.exit; report=timing.rpt; route=route.rpt; probe=system.ltx;;
    untimed) dir=bit-native132; donefile=$dir/exit; report=after.rpt; route=after.route; probe=debug_nets.ltx;;
    *) exit 2;;
esac
exec 8>"$kind.publish.lock"
flock -n 8
echo $$ >"$kind.publish.pid"
trap 'echo "$?" >"$kind.publish.exit"' EXIT
base=$PWD
echo waiting >"$kind.publish.stage"
until [[ -s $donefile ]];do sleep 20; done
[[ $(cat "$donefile") == 0 ]]
echo checking >"$kind.publish.stage"
(
    cd "$dir/output"
    sha256sum --quiet -c SHA256SUMS
    python3 - "$route" <<'PY'
from pathlib import Path
import sys,re
p=Path('system.bit')
with p.open('rb') as f: header=f.read(4096)
r=Path(sys.argv[1]).read_text()
def value(label):
    return int(re.search(re.escape(label)+r'\.+\s*:\s*(\d+)\s*:',r)[1])
if p.stat().st_size < 1000000 or b'xcvu37p-fsvh2892-2L-e\0' not in header or bytes.fromhex('3001800104b79093') not in header:
    raise SystemExit('wrong part or IDCODE')
if value('nets with routing errors') or not value('routable nets') or value('fully routed nets')!=value('routable nets'):
    raise SystemExit('incomplete routing')
PY
)
out=$(mktemp -d "$base/$kind.transfer.XXXXXXXX")
cp "$dir/output/"{system.bit,"$probe","$report","$route"} "$out/"
grep -m1 -A2 'WNS(ns)' "$out/$report" >"$out/timing.txt"
(cd "$out"; sha256sum system.bit timing.txt >hardware.sha256; sha256sum "$probe" "$report" "$route" >reports.sha256)
ssh_opts=(-i "$HOME/.ssh/id_rsa_132" -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=15 -o ServerAliveInterval=20 -p 2222)
host=yanjiarun@10.128.157.132
echo uploading >"$kind.publish.stage"
for attempt in {1..5}; do
    if tar -C "$out" -cf - . | ssh "${ssh_opts[@]}" "$host" "set -eu; test \$(hostname) = debian-qdma-dev; cd $release/$kind; test ! -f READY; mkdir -p incoming; cd incoming; tar xf -; sha256sum --quiet -c hardware.sha256 reports.sha256; cd ..; sha256sum --quiet -c software.sha256 runtime.sha256; mv incoming/* .; python3 -I -c 'import sys; sys.path.insert(0,\".\"); import control; control.bit_check(control.HERE/\"system.bit\")'; sha256sum hardware.sha256 reports.sha256 software.sha256 runtime.sha256 >READY.tmp; mv READY.tmp READY"; then
        echo published >"$kind.publish.stage"
        ssh "${ssh_opts[@]}" "$host" "cd $release && bash launch.sh $kind inspect"
        echo ready >"$kind.publish.stage"
        exit 0
    fi
    sleep 30
done
exit 1
