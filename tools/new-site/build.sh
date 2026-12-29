#!/bin/sh
# Compila il sito: rifà l'unità che registra controller e oggetti (il generatore), poi PasBuild.
# Uso: ./build.sh            compila (target/@NAME@)
#      ./build.sh livetest   compila e fa le prove dal vivo (src/test/pascal)
#      ./build.sh GOAL       un altro goal di PasBuild (clean, test…)
# PSP_HOME: il repository di Pascal Server Pages (il generatore); PSP_TOOLS: dove stanno Blaise e PasBuild.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
PSP_HOME=${PSP_HOME:-@REPO@}
PSP_TOOLS=${PSP_TOOLS:-@TOOLS@}
PASBUILD="$PSP_TOOLS/pasbuild/bin/pasbuild"
COMPILER="$PSP_TOOLS/blaise/src/compiler/target/blaise"
cd "$HERE"
# dove stanno libsqlite3, libgd e libturbojpeg: Blaise di suo cerca solo in /lib e /usr/lib
export LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}"
GOAL=${1:-compile}
if [ "$GOAL" != clean ]; then
  mkdir -p src/main/pascal/generated
  "$PSP_HOME/tools/pspbeans/target/pspbeans" --unit=@NAME@beans --output=src/main/pascal/generated/@NAME@beans.pas \
    $(find src/main/pascal -name '*.pas' -not -path '*/generated/*' -not -name '@NAME@.pas' | sort)
fi
if [ "$GOAL" = livetest ]; then
  LIVETEST=1 "$PASBUILD" test --compiler "$COMPILER"
else
  "$PASBUILD" "$GOAL" --compiler "$COMPILER"
fi
