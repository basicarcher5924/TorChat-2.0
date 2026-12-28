#!/bin/bash
# Cross-builds torchat.exe (win64). FPCW: script that calls ppcrossx64 with the
# unit paths of the FPC 3.2.2 RTL/packages for win64 and the Lazarus 3.0 LCL (win32).
set -e
cd "$(dirname "$0")/src/gui"
x86_64-w64-mingw32-windres -O res -o torchat.res torchat.rc
${FPCW:?} ${OUT:?}/units -Fu../core -WG -WR ${DEFS:-} -o$OUT/torchat.exe torchat.lpr | grep -E "Error|Fatal|lines compiled" || true
python3 ../../installer/checksum.py $OUT/torchat.exe
