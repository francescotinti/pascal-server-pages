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

# Il compilatore si rifà quando cambia il commit fissato: accanto al programma resta scritto quale è.
FATTO=$BLAISE_DIR/src/compiler/target/commit.txt
if [ ! -x "$BLAISE_DIR/src/compiler/target/blaise" ] || [ "$(cat "$FATTO" 2>/dev/null)" != "$BLAISE_COMMIT" ]; then
  mkdir -p "$BLAISE_DIR/dl"
  if [ ! -d "$BLAISE_DIR/src" ]; then
    git clone --quiet "$BLAISE_REPO" "$BLAISE_DIR/src"
  fi
  git -C "$BLAISE_DIR/src" cat-file -e "$BLAISE_COMMIT^{commit}" 2>/dev/null || git -C "$BLAISE_DIR/src" fetch --quiet origin
  git -C "$BLAISE_DIR/src" -c advice.detachedHead=false checkout --quiet "$BLAISE_COMMIT"
  if ! ls -d "$BLAISE_DIR"/dl/blaise-*/ > /dev/null 2>&1; then
    curl -fsSL -o "$BLAISE_DIR/dl/blaise.tar.gz" "$BLAISE_RELEASE"
    tar -xzf "$BLAISE_DIR/dl/blaise.tar.gz" -C "$BLAISE_DIR/dl"
  fi
  RELEASE=$(ls -d "$BLAISE_DIR"/dl/blaise-*/ | head -1)blaise
  mkdir -p "$BLAISE_DIR/src/compiler/target"
  rm -f "$BLAISE_DIR/src/compiler/target/blaise"
  (cd "$BLAISE_DIR/src" && "$RELEASE" --source compiler/src/main/pascal/Blaise.pas \
    --unit-path compiler/src/main/pascal --unit-path stdlib/src/main/pascal \
    --output compiler/target/blaise)
  # il compilatore costruito dai sorgenti trova così la libreria standard
  printf 'unit-path=../../stdlib/src/main/pascal\n' > "$BLAISE_DIR/src/compiler/target/blaise.cfg"
  printf '%s\n' "$BLAISE_COMMIT" > "$FATTO"
fi
# basedb, la libreria dei driver delle basi di dati (un progetto a sé): i sorgenti al commit fissato,
# sotto $TOOLS/basedb, oppure quelli di BASEDB_SRC se è detto (per lavorarci). PasBuild la vuole
# installata nel suo deposito locale: si reinstalla a ogni chiamata, costa un paio di secondi.
if [ -z "${BASEDB_SRC:-}" ]; then
  BASEDB_SRC=$TOOLS/basedb
  if [ ! -d "$BASEDB_SRC/.git" ]; then
    git clone --quiet "$BASEDB_REPO" "$BASEDB_SRC"
  fi
  if [ "$(git -C "$BASEDB_SRC" rev-parse HEAD)" != "$BASEDB_COMMIT" ]; then
    git -C "$BASEDB_SRC" cat-file -e "$BASEDB_COMMIT^{commit}" 2>/dev/null || git -C "$BASEDB_SRC" fetch --quiet origin
    git -C "$BASEDB_SRC" -c advice.detachedHead=false checkout --quiet "$BASEDB_COMMIT"
  fi
fi
if [ ! -f "$BASEDB_SRC/project.xml" ]; then
  echo "ERRORE: in $BASEDB_SRC non c'è la libreria basedb" >&2
  exit 1
fi
(cd "$BASEDB_SRC" && LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}" \
  "$PASBUILD_DIR/pasbuild" install --compiler "$BLAISE_DIR/src/compiler/target/blaise" > "$TOOLS/basedb-install.log" 2>&1) || {
  echo "ERRORE: basedb non si installa (vedi $TOOLS/basedb-install.log)" >&2; exit 1; }
echo "blaise:   $BLAISE_DIR/src/compiler/target/blaise"
echo "pasbuild: $PASBUILD_DIR/pasbuild"
echo "basedb:   $BASEDB_SRC"
