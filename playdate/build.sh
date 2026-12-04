#!/bin/sh
# Build the Playdate bundle from the shared core.
#   export PLAYDATE_SDK_PATH=/path/to/playdate-sdk
#   ./build.sh
set -e
cd "$(dirname "$0")"

[ -n "$PLAYDATE_SDK_PATH" ] || { echo "set PLAYDATE_SDK_PATH first" >&2; exit 1; }

# the pdx is a flat folder: main.lua beside the core it imports
rm -rf .build
mkdir -p .build
cp main.lua pdxinfo .build/
cp ../core/core.lua ../core/data.lua .build/

"$PLAYDATE_SDK_PATH/bin/pdc" .build SlimeSoccer.pdx
echo "built SlimeSoccer.pdx"

command -v lua >/dev/null && lua mock/run.lua || true
