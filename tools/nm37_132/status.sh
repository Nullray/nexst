#!/bin/bash
set -eu
cd "$(dirname "$0")"
for mode in timed untimed;do
    echo "$mode"
    if [[ -s $mode/READY ]]; then
        bash launch.sh "$mode" inspect
        cat "$mode/timing.txt"
    else
        echo 'Waiting for non-CIV bitstream'
    fi
done
