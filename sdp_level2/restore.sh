#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
git apply --check platform.patch nvme.patch experiments.patch
git apply platform.patch nvme.patch experiments.patch
chmod +x timed_dma/run.sh timed_dma/start

echo 'Use FireSim 396ef364237f387efec29da798981374c3f7d9d0 at vendor/firesim and apply firesim.patch inside it. Supply original inputs listed in external.sha256 and linux/images.sha256.'
