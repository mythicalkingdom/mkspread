#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# mkwininstall.sh - the Windows program (win64) and its Inno Setup installer, built on Linux with wine
#
#   MK_WIN64_UNITS=.../rtl/units/x86_64-win64 tools/mkwininstall.sh [--no-build] [--no-setup]
#
#   needs: the win64 cross compiler and the win64 units of the run-time library (mkrtl/tools/winfpc.sh), wine, and Inno Setup 6 or 7:
#     INNO_ISCC   the path of ISCC.exe as a Linux path  (default: Inno Setup in C:\Program Files of ~/.wine, else $INNO_PREFIX/drive_c/InnoSetup/ISCC.exe)
#     INNO_PREFIX the wine prefix of Inno Setup         (default: ~/.wine when it has Inno Setup, else $HOME/.wine-inno)
#   VERSION     the version of the setup (default: ProgramVersion in src/version.pas)
#   output:     build/win/mkspreadt.exe  and  build/mkspread-<version>-setup.exe
cd "$(dirname "$0")/.." || exit 1
BUILD=1; SETUP=1
for a in "$@"; do case "$a" in --no-build) BUILD=0;; --no-setup) SETUP=0;; esac; done
VERSION=${VERSION:-$(sed -n "s/^ *ProgramVersion = '\(.*\)';/\1/p" src/version.pas | head -1)}
[ -n "$VERSION" ] || { echo "mkwininstall: no version in src/version.pas" >&2; exit 1; }
MK_WIN64_UNITS=${MK_WIN64_UNITS:-$HOME/.local/share/fpc-win64/fpcsrc/rtl/units/x86_64-win64}
export MK_WIN64_UNITS
mkdir -p build/win
if [ $BUILD = 1 ]; then
  [ -f "$MK_WIN64_UNITS/sysutils.ppu" ] || { echo "mkwininstall: set MK_WIN64_UNITS (the win64 units of the run-time library)" >&2; exit 2; }
  P=$(cd "$MK_WIN64_UNITS/../../.." && pwd)/packages
  rm -f build/win/mkspreadt.exe
  mkrtl/tools/winfpc.sh -Mobjfpc -Sh -O2 -XX -Xs -Fumktui/src -Fumksheet/src -Fimktui/src -Fu"$P/rtl-generics/src" -Fi"$P/rtl-generics/src" \
    -FEbuild/win -omkspreadt.exe src/mkspreadt.pas > build/win/build.log 2>&1 \
    || { grep -E "Error|Fatal" build/win/build.log | head -5; echo "mkwininstall: the build failed (build/win/build.log)" >&2; exit 1; }
  echo "mkwininstall: build/win/mkspreadt.exe built"
fi
[ $SETUP = 1 ] || exit 0
PREFIX=${INNO_PREFIX:-}
ISCC=${INNO_ISCC:-}
if [ -z "$ISCC" ] && [ -z "$PREFIX" ]; then
  ISCC=$(ls -d "$HOME"/.wine/drive_c/Program\ Files*/Inno\ Setup*/ISCC.exe 2>/dev/null | tail -1)
  [ -n "$ISCC" ] && PREFIX=$HOME/.wine
fi
PREFIX=${PREFIX:-$HOME/.wine-inno}
ISCC=${ISCC:-$PREFIX/drive_c/InnoSetup/ISCC.exe}
[ -f "$ISCC" ] || { echo "mkwininstall: ISCC.exe not found at $ISCC (see the top of this script)" >&2; exit 2; }
export WINEPREFIX=$PREFIX WINEDEBUG=-all
W() { winepath -w "$1"; }
SRCW=$(W "$(pwd)"); BINW=$(W "$(pwd)/build/win"); OUTW=$(W "$(pwd)/build")
wine "$ISCC" /Qp "/DSrc=$SRCW" "/DBin=$BINW" "/DVersion=$VERSION" "/DOutDirX=$OUTW" "$(W "$(pwd)/packaging/windows/mkspread.iss")" || exit 1
ls -l build/mkspread-"$VERSION"-setup.exe
