#!/bin/sh
# Crea un sito nuovo fuori da questo repository, pronto da compilare: una copia di examples/starter
# (una pagina e un controller) col nome scelto, il motore fra le dipendenze e un build.sh suo
# (tools/new-site/: il build.sh e il README che il sito riceve).
# Uso: tools/new-site.sh CARTELLA [NOME]
#   tools/new-site.sh ~/siti/agenda            # il programma si chiama agenda
#   tools/new-site.sh ~/siti/prova rubrica     # cartella prova, programma rubrica
# NOME: lettere minuscole e cifre, comincia con una lettera (è anche il nome di un'unità Pascal).
# Il motore e la libreria delle prove vanno nel deposito locale di PasBuild (~/.pasbuild/repository):
# lo script li installa la prima volta e ogni volta che il repository è cambiato (quattro minuti);
# NEW_SITE_INSTALL=no lo salta.
set -eu
REPO=$(cd "$(dirname "$0")/.." && pwd)
TARGET=${1:?manca la cartella del sito nuovo}
NAME=${2:-$(basename "$TARGET")}
case "$NAME" in
  ''|[!a-z]*|*[!a-z0-9]*) echo "nome non valido: «$NAME» (lettere minuscole e cifre, comincia con una lettera)" >&2; exit 2;;
  starter|psp|testclient) echo "nome già usato: «$NAME»" >&2; exit 2;;
esac
if [ -e "$TARGET" ] && [ -n "$(ls -A "$TARGET" 2>/dev/null)" ]; then
  echo "$TARGET esiste e non è vuota: non la tocco" >&2; exit 2
fi
TOOLS=${PSP_TOOLS:-$HOME/.cache/psp}

# il motore nel deposito locale: installato per questo stato del repository?
STAMP="$TOOLS/new-site.installed"
STATE="$(git -C "$REPO" rev-parse HEAD 2>/dev/null || echo '?') $(git -C "$REPO" status --porcelain --untracked-files=no 2>/dev/null | cksum)"
if [ "${NEW_SITE_INSTALL:-yes}" != no ] && { [ ! -d "$HOME/.pasbuild/repository/psp" ] || [ "$(cat "$STAMP" 2>/dev/null)" != "$STATE" ]; }; then
  echo "installo il motore e la libreria delle prove nel deposito locale di PasBuild (quattro minuti)…"
  { "$REPO/build.sh" install -m psp && "$REPO/build.sh" install -m testclient; } > "$TOOLS/new-site.log" 2>&1 \
    || { tail -20 "$TOOLS/new-site.log" >&2; echo "ERRORE: l'installazione non è riuscita ($TOOLS/new-site.log)" >&2; exit 1; }
  printf '%s\n' "$STATE" > "$STAMP"
fi
[ -x "$REPO/tools/pspbeans/target/pspbeans" ] || { echo "manca il generatore: prima ./build.sh nel repository" >&2; exit 1; }

mkdir -p "$TARGET"
TARGET=$(cd "$TARGET" && pwd)
(cd "$REPO/examples/starter" && tar -cf - --exclude=./target --exclude=./README.md .) | (cd "$TARGET" && tar -xf -)
cd "$TARGET"
mv src/main/pascal/starter.pas "src/main/pascal/$NAME.pas"
mv src/main/pascal/generated/starterbeans.pas "src/main/pascal/generated/${NAME}beans.pas"
mv src/test/pascal/starter.livetests.pas "src/test/pascal/$NAME.livetests.pas"
# il nome: nel programma, nell'unità generata, nelle prove, nello script d'avvio
sed -i -e "s/starterbeans/${NAME}beans/g" -e "s/program starter;/program $NAME;/" -e "s/PspRunHttpServer('starter')/PspRunHttpServer('$NAME')/" \
  -e "s|./build.sh compile -m starter|./build.sh|" -e "s|examples/starter/run.sh|./run.sh|" \
  "src/main/pascal/$NAME.pas" "src/main/pascal/generated/${NAME}beans.pas"
sed -i -e "s/starter\.livetests/$NAME.livetests/g" -e "s|'/starter'|'/$NAME'|" -e "s|\.cache/psp/starter|.cache/psp/$NAME|" -e "s|target/starter|target/$NAME|" \
  src/test/pascal/testrunner.pas "src/test/pascal/$NAME.livetests.pas"
sed -i -e "s|target/starter|target/$NAME|" run.sh
# project.xml: nome e versione, e il motore come dipendenza al posto dei moduli del repository
awk -v name="$NAME" '
  /<!-- Un sito vuoto/ { next }
  /<name>starter<\/name>/ { print "  <name>" name "</name>"; print "  <version>0.1.0</version>"; print "  <author>Me</author>"; print "  <license>MIT</license>"; next }
  /<dependencies>/ { print; print "    <dependency>"; print "      <name>psp</name>"; print "      <version>0.1.0</version>"; print "    </dependency>"; print "    <dependency>"; print "      <name>testclient</name>"; print "      <version>0.1.0</version>"; print "    </dependency>"; next }
  /<moduleDependencies>/ { skipping = 1 }
  skipping { if ($0 ~ /<\/moduleDependencies>/) { skipping = 0; blank = 1 } next }
  blank && /^[[:space:]]*$/ { blank = 0; next }
  { blank = 0; gsub(/starter\.pas/, name ".pas"); gsub(/<executableName>starter</, "<executableName>" name "<"); print }
' project.xml > project.xml.new && mv project.xml.new project.xml
for FILE in build.sh README.md; do
  sed -e "s|@NAME@|$NAME|g" -e "s|@REPO@|$REPO|g" -e "s|@TOOLS@|$TOOLS|g" "$REPO/tools/new-site/$FILE" > "$FILE"
done
chmod +x build.sh run.sh

echo "sito creato in $TARGET"
echo "  cd $TARGET && ./build.sh && ./run.sh 8080 --dev"
