#!/bin/sh
# Prepara gli strumenti alle versioni di toolchain.version, sotto ~/.cache/psp (o PSP_TOOLS):
#   - Blaise compilato dai sorgenti a tappe, partendo dal programma della release: l'ultima tappa è il
#     compilatore che ricompila sé stesso;
#   - PasBuild, il programma pronto della release.
# Stampa i due percorsi. Rieseguito non rifà nulla di ciò che c'è già. Solo Linux x86_64.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/toolchain.version"
TOOLS=${PSP_TOOLS:-$HOME/.cache/psp}
BLAISE_DIR=$TOOLS/blaise
PASBUILD_DIR=$TOOLS/pasbuild/bin

# PasBuild si riscarica quando cambia la versione fissata: accanto al programma resta scritto quale è.
if [ ! -x "$PASBUILD_DIR/pasbuild" ] || [ "$(cat "$PASBUILD_DIR/version" 2> /dev/null)" != "$PASBUILD_VERSION" ]; then
  mkdir -p "$PASBUILD_DIR"
  curl -fsSL -o "$PASBUILD_DIR/pasbuild.zip" "$PASBUILD_RELEASE"
  (cd "$PASBUILD_DIR" && unzip -q -o pasbuild.zip && chmod +x pasbuild)
  echo "$PASBUILD_VERSION" > "$PASBUILD_DIR/version"
fi

# Il compilatore si rifà quando cambia il commit fissato: accanto al programma resta scritto quale è.
FATTO=$BLAISE_DIR/src/compiler/target/commit.txt
if [ ! -x "$BLAISE_DIR/src/compiler/target/blaise" ] || [ "$(cat "$FATTO" 2>/dev/null)" != "$BLAISE_COMMIT" ]; then
  mkdir -p "$BLAISE_DIR/dl"
  if [ ! -d "$BLAISE_DIR/src" ]; then
    git clone --quiet "$BLAISE_REPO" "$BLAISE_DIR/src"
  fi
  # il programma della release si riscarica quando cambia la release da cui partire
  if ! ls -d "$BLAISE_DIR"/dl/blaise-*/ > /dev/null 2>&1 || [ "$(cat "$BLAISE_DIR/dl/release.txt" 2>/dev/null)" != "$BLAISE_RELEASE" ]; then
    rm -rf "$BLAISE_DIR/dl"
    mkdir -p "$BLAISE_DIR/dl"
    curl -fsSL -o "$BLAISE_DIR/dl/blaise.tar.gz" "$BLAISE_RELEASE"
    tar -xzf "$BLAISE_DIR/dl/blaise.tar.gz" -C "$BLAISE_DIR/dl"
    printf '%s\n' "$BLAISE_RELEASE" > "$BLAISE_DIR/dl/release.txt"
  fi
  RELEASE=$(ls -d "$BLAISE_DIR"/dl/blaise-*/ | head -1)blaise
  TARGET=$BLAISE_DIR/src/compiler/target
  # Via tutto ciò che ha lasciato il compilatore di prima: due versioni nella stessa cartella si confondono
  # i file .o e la libreria di base già compilata.
  rm -rf "$TARGET"
  # Il compilatore nasce a tappe, ognuna compilata dal compilatore della tappa prima (la prima dal
  # programma della release): i commit di BLAISE_BRIDGE, poi quello fissato, poi quello fissato un'altra
  # volta. Fra una release e l'altra una tappa sola non basta: il programma della release non sa compilare
  # i sorgenti più nuovi (per questo BLAISE_BRIDGE), e ciò che compila si porta dietro la libreria di base
  # della release, a cui mancano le funzioni nate dopo (al commit 22dca1fc _ParseWholeInt, quella di
  # TryStrToInt: resta un nome che nessuno risolve). L'ultima tappa è il compilatore che ricompila sé
  # stesso, con la libreria di base rifatta dai suoi sorgenti: è quello che resta.
  COMPILATORE=$RELEASE
  for TAPPA in $BLAISE_BRIDGE $BLAISE_COMMIT $BLAISE_COMMIT; do
    git -C "$BLAISE_DIR/src" cat-file -e "$TAPPA^{commit}" 2>/dev/null || git -C "$BLAISE_DIR/src" fetch --quiet origin
    git -C "$BLAISE_DIR/src" -c advice.detachedHead=false checkout --quiet "$TAPPA"
    mkdir -p "$TARGET/nuovo"
    # la libreria di base (RTL) è quella dei sorgenti che si compilano, non quella accanto al programma
    # che compila: senza dirlo il compilatore nuovo nasce con nomi che nessuno risolve (_AtomicCASInt32)
    rm -rf "$BLAISE_DIR/rtl-tappa"
    (cd "$BLAISE_DIR/src" && "$COMPILATORE" --source compiler/src/main/pascal/Blaise.pas \
      --unit-path compiler/src/main/pascal --unit-path stdlib/src/main/pascal \
      --rtl-src compiler/src/main/pascal --rtl-cache "$BLAISE_DIR/rtl-tappa" \
      --output compiler/target/nuovo/blaise)
    # il nuovo prende il posto del vecchio, senza i file .o né la libreria di base che il vecchio ha lasciato
    mv "$TARGET/nuovo/blaise" "$BLAISE_DIR/blaise.nuovo"
    rm -rf "$TARGET"
    mkdir -p "$TARGET"
    mv "$BLAISE_DIR/blaise.nuovo" "$TARGET/blaise"
    COMPILATORE=compiler/target/blaise
  done
  rm -rf "$BLAISE_DIR/rtl-tappa"
  # il compilatore costruito dai sorgenti trova così la libreria di base e quella standard
  printf 'rtl-src=../src/main/pascal\nunit-path=../../stdlib/src/main/pascal\n' > "$BLAISE_DIR/src/compiler/target/blaise.cfg"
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
# migrationsdb, la libreria delle migrazioni dello schema (un progetto a sé, sopra basedb): come basedb,
# al commit fissato sotto $TOOLS/migrationsdb, oppure i sorgenti di MIGRATIONSDB_SRC. Va dopo basedb.
if [ -z "${MIGRATIONSDB_SRC:-}" ]; then
  MIGRATIONSDB_SRC=$TOOLS/migrationsdb
  if [ ! -d "$MIGRATIONSDB_SRC/.git" ]; then
    git clone --quiet "$MIGRATIONSDB_REPO" "$MIGRATIONSDB_SRC"
  fi
  if [ "$(git -C "$MIGRATIONSDB_SRC" rev-parse HEAD)" != "$MIGRATIONSDB_COMMIT" ]; then
    git -C "$MIGRATIONSDB_SRC" cat-file -e "$MIGRATIONSDB_COMMIT^{commit}" 2>/dev/null || git -C "$MIGRATIONSDB_SRC" fetch --quiet origin
    git -C "$MIGRATIONSDB_SRC" -c advice.detachedHead=false checkout --quiet "$MIGRATIONSDB_COMMIT"
  fi
fi
if [ ! -f "$MIGRATIONSDB_SRC/project.xml" ]; then
  echo "ERRORE: in $MIGRATIONSDB_SRC non c'è la libreria migrationsdb" >&2
  exit 1
fi
(cd "$MIGRATIONSDB_SRC" && LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}" \
  "$PASBUILD_DIR/pasbuild" install --compiler "$BLAISE_DIR/src/compiler/target/blaise" > "$TOOLS/migrationsdb-install.log" 2>&1) || {
  echo "ERRORE: migrationsdb non si installa (vedi $TOOLS/migrationsdb-install.log)" >&2; exit 1; }
# pasbernate, la libreria dell'ORM (un progetto a sé, sopra basedb): come basedb, al commit fissato sotto
# $TOOLS/pasbernate, oppure i sorgenti di PASBERNATE_SRC. Va dopo basedb.
if [ -z "${PASBERNATE_SRC:-}" ]; then
  PASBERNATE_SRC=$TOOLS/pasbernate
  if [ ! -d "$PASBERNATE_SRC/.git" ]; then
    git clone --quiet "$PASBERNATE_REPO" "$PASBERNATE_SRC"
  fi
  if [ "$(git -C "$PASBERNATE_SRC" rev-parse HEAD)" != "$PASBERNATE_COMMIT" ]; then
    git -C "$PASBERNATE_SRC" cat-file -e "$PASBERNATE_COMMIT^{commit}" 2>/dev/null || git -C "$PASBERNATE_SRC" fetch --quiet origin
    git -C "$PASBERNATE_SRC" -c advice.detachedHead=false checkout --quiet "$PASBERNATE_COMMIT"
  fi
fi
if [ ! -f "$PASBERNATE_SRC/project.xml" ]; then
  echo "ERRORE: in $PASBERNATE_SRC non c'è la libreria pasbernate" >&2
  exit 1
fi
(cd "$PASBERNATE_SRC" && LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}" \
  "$PASBUILD_DIR/pasbuild" install --compiler "$BLAISE_DIR/src/compiler/target/blaise" > "$TOOLS/pasbernate-install.log" 2>&1) || {
  echo "ERRORE: pasbernate non si installa (vedi $TOOLS/pasbernate-install.log)" >&2; exit 1; }
# authdb, la libreria dell'autenticazione (parole d'ordine, codici a tempo, JWT in lettura, cliente OpenID
# Connect; un progetto a sé, sopra basedb): come le altre due, al commit fissato sotto $TOOLS/authdb, oppure
# i sorgenti di AUTHDB_SRC. Va dopo basedb.
if [ -z "${AUTHDB_SRC:-}" ]; then
  AUTHDB_SRC=$TOOLS/authdb
  if [ ! -d "$AUTHDB_SRC/.git" ]; then
    git clone --quiet "$AUTHDB_REPO" "$AUTHDB_SRC"
  fi
  if [ "$(git -C "$AUTHDB_SRC" rev-parse HEAD)" != "$AUTHDB_COMMIT" ]; then
    git -C "$AUTHDB_SRC" cat-file -e "$AUTHDB_COMMIT^{commit}" 2>/dev/null || git -C "$AUTHDB_SRC" fetch --quiet origin
    git -C "$AUTHDB_SRC" -c advice.detachedHead=false checkout --quiet "$AUTHDB_COMMIT"
  fi
fi
if [ ! -f "$AUTHDB_SRC/project.xml" ]; then
  echo "ERRORE: in $AUTHDB_SRC non c'è la libreria authdb" >&2
  exit 1
fi
(cd "$AUTHDB_SRC" && LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}" \
  "$PASBUILD_DIR/pasbuild" install --compiler "$BLAISE_DIR/src/compiler/target/blaise" > "$TOOLS/authdb-install.log" 2>&1) || {
  echo "ERRORE: authdb non si installa (vedi $TOOLS/authdb-install.log)" >&2; exit 1; }
# logkit, la libreria dei registri (logger a gerarchia, livelli, file che ruotano, JSON, configurazione
# in stile log4j; un progetto a sé, senza dipendenze): come le altre, al commit fissato sotto $TOOLS/logkit,
# oppure i sorgenti di LOGKIT_SRC.
if [ -z "${LOGKIT_SRC:-}" ]; then
  LOGKIT_SRC=$TOOLS/logkit
  if [ ! -d "$LOGKIT_SRC/.git" ]; then
    git clone --quiet "$LOGKIT_REPO" "$LOGKIT_SRC"
  fi
  if [ "$(git -C "$LOGKIT_SRC" rev-parse HEAD)" != "$LOGKIT_COMMIT" ]; then
    git -C "$LOGKIT_SRC" cat-file -e "$LOGKIT_COMMIT^{commit}" 2>/dev/null || git -C "$LOGKIT_SRC" fetch --quiet origin
    git -C "$LOGKIT_SRC" -c advice.detachedHead=false checkout --quiet "$LOGKIT_COMMIT"
  fi
fi
if [ ! -f "$LOGKIT_SRC/project.xml" ]; then
  echo "ERRORE: in $LOGKIT_SRC non c'è la libreria logkit" >&2
  exit 1
fi
(cd "$LOGKIT_SRC" && LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}" \
  "$PASBUILD_DIR/pasbuild" install --compiler "$BLAISE_DIR/src/compiler/target/blaise" > "$TOOLS/logkit-install.log" 2>&1) || {
  echo "ERRORE: logkit non si installa (vedi $TOOLS/logkit-install.log)" >&2; exit 1; }
# validator, la libreria dei controlli sui valori (cifre di controllo, codici, indirizzi di rete, posta, URL;
# un progetto a sé, senza dipendenze): come le altre, al commit fissato sotto $TOOLS/validator, oppure i
# sorgenti di VALIDATOR_SRC.
if [ -z "${VALIDATOR_SRC:-}" ]; then
  VALIDATOR_SRC=$TOOLS/validator
  if [ ! -d "$VALIDATOR_SRC/.git" ]; then
    git clone --quiet "$VALIDATOR_REPO" "$VALIDATOR_SRC"
  fi
  if [ "$(git -C "$VALIDATOR_SRC" rev-parse HEAD)" != "$VALIDATOR_COMMIT" ]; then
    git -C "$VALIDATOR_SRC" cat-file -e "$VALIDATOR_COMMIT^{commit}" 2>/dev/null || git -C "$VALIDATOR_SRC" fetch --quiet origin
    git -C "$VALIDATOR_SRC" -c advice.detachedHead=false checkout --quiet "$VALIDATOR_COMMIT"
  fi
fi
if [ ! -f "$VALIDATOR_SRC/project.xml" ]; then
  echo "ERRORE: in $VALIDATOR_SRC non c'è la libreria validator" >&2
  exit 1
fi
(cd "$VALIDATOR_SRC" && LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}" \
  "$PASBUILD_DIR/pasbuild" install --compiler "$BLAISE_DIR/src/compiler/target/blaise" > "$TOOLS/validator-install.log" 2>&1) || {
  echo "ERRORE: validator non si installa (vedi $TOOLS/validator-install.log)" >&2; exit 1; }
# mailkit, la libreria della posta in uscita (messaggi, cliente SMTP con TLS e autenticazione;
# un progetto a sé, senza dipendenze): come le altre, al commit fissato sotto $TOOLS/mailkit, oppure i
# sorgenti di MAILKIT_SRC.
if [ -z "${MAILKIT_SRC:-}" ]; then
  MAILKIT_SRC=$TOOLS/mailkit
  if [ ! -d "$MAILKIT_SRC/.git" ]; then
    git clone --quiet "$MAILKIT_REPO" "$MAILKIT_SRC"
  fi
  if [ "$(git -C "$MAILKIT_SRC" rev-parse HEAD)" != "$MAILKIT_COMMIT" ]; then
    git -C "$MAILKIT_SRC" cat-file -e "$MAILKIT_COMMIT^{commit}" 2>/dev/null || git -C "$MAILKIT_SRC" fetch --quiet origin
    git -C "$MAILKIT_SRC" -c advice.detachedHead=false checkout --quiet "$MAILKIT_COMMIT"
  fi
fi
if [ ! -f "$MAILKIT_SRC/project.xml" ]; then
  echo "ERRORE: in $MAILKIT_SRC non c'è la libreria mailkit" >&2
  exit 1
fi
(cd "$MAILKIT_SRC" && LIBRARY_PATH="/usr/lib64:/usr/lib/x86_64-linux-gnu${LIBRARY_PATH:+:$LIBRARY_PATH}" \
  "$PASBUILD_DIR/pasbuild" install --compiler "$BLAISE_DIR/src/compiler/target/blaise" > "$TOOLS/mailkit-install.log" 2>&1) || {
  echo "ERRORE: mailkit non si installa (vedi $TOOLS/mailkit-install.log)" >&2; exit 1; }
echo "blaise:   $BLAISE_DIR/src/compiler/target/blaise"
echo "pasbuild: $PASBUILD_DIR/pasbuild"
echo "basedb:   $BASEDB_SRC"
echo "migrationsdb: $MIGRATIONSDB_SRC"
echo "pasbernate: $PASBERNATE_SRC"
echo "authdb:   $AUTHDB_SRC"
echo "logkit:   $LOGKIT_SRC"
echo "validator: $VALIDATOR_SRC"
echo "mailkit:  $MAILKIT_SRC"
