#!/bin/sh
# Compila e prova la versione per Blaise con PasBuild. Uso: ./build.sh [goal di PasBuild, default: test]
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
TOOLS=${PSP_TOOLS:-$HOME/.cache/psp}
"$HERE/toolchain.sh" > /dev/null
cd "$HERE"
exec "$TOOLS/pasbuild/bin/pasbuild" "${1:-test}" --compiler "$TOOLS/blaise/src/compiler/target/blaise"
