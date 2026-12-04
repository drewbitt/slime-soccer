#!/bin/sh
# Build the cart: one Lua chunk = core + front-end.
#   ./build.sh                     -> build/cart.lua (load in TIC-80's editor)
#   tic80 on PATH                  -> also packs slime_soccer.tic
set -e
cd "$(dirname "$0")"

mkdir -p build
{
  printf '(function()\n'
  cat ../core/core.lua
  printf '\nend)()\n'
  cat main.lua
} > build/cart.lua

echo "wrote build/cart.lua ($(wc -l < build/cart.lua) lines)"

if command -v tic80 >/dev/null; then
  rm -f build/slime_soccer.tic
  tic80 --cli --fs . --cmd "new lua slime_soccer & import code build/cart.lua & save build/slime_soccer.tic & exit"
  test -s build/slime_soccer.tic
  mv build/slime_soccer.tic slime_soccer.tic
  echo "wrote slime_soccer.tic"
fi

if command -v lua >/dev/null; then
  lua mock/run.lua
fi
