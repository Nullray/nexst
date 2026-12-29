#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
git apply --directory=sdp_level2 --check sdp_level2/platform.patch sdp_level2/nvme.patch sdp_level2/experiments.patch
git apply --directory=sdp_level2 sdp_level2/platform.patch sdp_level2/nvme.patch sdp_level2/experiments.patch
chmod +x sdp_level2/timed_dma/run.sh sdp_level2/timed_dma/start

echo 'Use FireSim 396ef364237f387efec29da798981374c3f7d9d0 at vendor/firesim and apply firesim.patch inside it. Supply original inputs listed in external.sha256 and linux/images.sha256.'
