#!/bin/sh
# Build the cart: one Lua chunk = core + data + front-end.
#   ./build.sh                     -> build/cart.lua (load in TIC-80's editor)
#   tic80 on PATH                  -> also packs slime_soccer.tic
set -e
cd "$(dirname "$0")"

mkdir -p build
# each core file ends in `return <table>`, which would end the chunk early; the
# globals it sets just before that are all the cart needs
{
  sed 's/^return M$//' ../core/core.lua
  sed 's/^return d$//' ../core/data.lua
  cat main.lua
} > build/cart.lua

echo "wrote build/cart.lua ($(wc -l < build/cart.lua) lines)"

if command -v tic80 >/dev/null; then
  tic80 --cli --fs . --cmd "new lua slime_soccer & import code build/cart.lua & save slime_soccer.tic & exit"
  echo "wrote slime_soccer.tic"
fi

if command -v lua >/dev/null; then
  lua mock/run.lua
fi
