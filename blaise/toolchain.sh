#!/bin/sh
# Prepara gli strumenti alle versioni di toolchain.version, sotto ~/.cache/psp (o PSP_TOOLS):
#   - Blaise compilato dai sorgenti con il programma della release, come dice il suo README;
#   - PasBuild, il programma pronto della release.
# Stampa i due percorsi. Rieseguito non rifà nulla di ciò che c'è già. Solo Linux x86_64.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/toolchain.version"
TOOLS=${PSP_TOOLS:-$HOME/.cache/psp}
BLAISE_DIR=$TOOLS/blaise
PASBUILD_DIR=$TOOLS/pasbuild/bin

if [ ! -x "$PASBUILD_DIR/pasbuild" ]; then
  mkdir -p "$PASBUILD_DIR"
  curl -fsSL -o "$PASBUILD_DIR/pasbuild.zip" "$PASBUILD_RELEASE"
  (cd "$PASBUILD_DIR" && unzip -q -o pasbuild.zip && chmod +x pasbuild)
fi

if [ ! -x "$BLAISE_DIR/src/compiler/target/blaise" ]; then
  mkdir -p "$BLAISE_DIR/dl"
  if [ ! -d "$BLAISE_DIR/src" ]; then
    git clone --quiet "$BLAISE_REPO" "$BLAISE_DIR/src"
  fi
  git -C "$BLAISE_DIR/src" -c advice.detachedHead=false checkout --quiet "$BLAISE_TAG"
  curl -fsSL -o "$BLAISE_DIR/dl/blaise.tar.gz" "$BLAISE_RELEASE"
  tar -xzf "$BLAISE_DIR/dl/blaise.tar.gz" -C "$BLAISE_DIR/dl"
  RELEASE=$(ls -d "$BLAISE_DIR"/dl/blaise-*/ | head -1)blaise
  mkdir -p "$BLAISE_DIR/src/compiler/target"
  (cd "$BLAISE_DIR/src" && "$RELEASE" --source compiler/src/main/pascal/Blaise.pas \
    --unit-path compiler/src/main/pascal --unit-path stdlib/src/main/pascal \
    --output compiler/target/blaise)
  # il compilatore costruito dai sorgenti trova così la libreria standard
  printf 'unit-path=../../stdlib/src/main/pascal\n' > "$BLAISE_DIR/src/compiler/target/blaise.cfg"
fi
echo "blaise:   $BLAISE_DIR/src/compiler/target/blaise"
echo "pasbuild: $PASBUILD_DIR/pasbuild"
