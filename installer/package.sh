#!/bin/bash
# package.sh <torchat.exe> <unpacked Tor Expert Bundle> <output dir>
set -e
EXE=$(realpath "$1"); TOR=$(realpath "$2"); mkdir -p "$3"; OUT=$(realpath "$3")
ROOT=$(realpath "$(dirname "$0")/..")
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
APP="$TMP/TorChat"; mkdir -p "$APP/Tor"
cp "$EXE" "$APP/torchat.exe"
sed 's/\r*$/\r/' "$ROOT/LEEME.txt" > "$APP/LEEME.txt"
sed 's/\r*$/\r/' "$ROOT/LICENSE.txt" > "$APP/LICENSE.txt"
cp "$TOR/tor/tor.exe" "$APP/Tor/"
for l in tor openssl libevent zlib; do cp "$TOR/docs/$l.txt" "$APP/Tor/LICENSE-$l.txt"; done
rm -f "$OUT"/TorChat-*
makensis -V2 -DAPPDIR="$APP" -DOUTFILE="$OUT/TorChat-Setup.exe" "$ROOT/installer/torchat.nsi"
python3 "$ROOT/installer/checksum.py" "$OUT/TorChat-Setup.exe"
mkdir -p "$TMP/src/TorChat-3.2" && tar -C "$ROOT" --exclude=./dist --exclude='*.res' -c . | tar -C "$TMP/src/TorChat-3.2" -x
# one single file with everything
ALL="$TMP/TorChat-3.2-Windows11"; mkdir -p "$ALL"
cp "$OUT/TorChat-Setup.exe" "$APP/LEEME.txt" "$ALL/"
mv "$APP" "$ALL/TorChat-portable"
(cd "$TMP/src" && zip -qr9 "$ALL/TorChat-3.2-fuentes.zip" TorChat-3.2)
(cd "$ALL" && sha256sum TorChat-Setup.exe TorChat-portable/torchat.exe TorChat-portable/Tor/tor.exe | sed 's/$/\r/' > SHA256.txt)
(cd "$TMP" && zip -qr9 "$OUT/TorChat-3.2-Windows11.zip" TorChat-3.2-Windows11)
rm "$OUT/TorChat-Setup.exe"
(cd "$OUT" && sha256sum TorChat-* && ls -l)
