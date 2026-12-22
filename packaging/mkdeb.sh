#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds build/mkspread_<version>_<arch>.deb from the program in build/ (make deb builds it first; the program is mkspread).
#
#   packaging/mkdeb.sh                       the amd64 (or whatever this machine is) package from build/mkspread
#   ARCH=arm64 packaging/mkdeb.sh            the arm64 package from build/arm64/mkspread (make arm64; make deb-arm64 does both)
#   VERSION=1.0 packaging/mkdeb.sh           another version (default: ProgramVersion in src/version.pas)
#   DEB_MAINTAINER="Name <mail>" ...         another maintainer line
#
# The package: the program in /usr/bin, the manual page, the documents and the licence in /usr/share.  The program is
# linked statically, so there is nothing to depend on.  Needs dpkg-deb; fakeroot makes the files belong to root.
set -eu
cd "$(dirname "$0")/.."
ARCH=${ARCH:-$(dpkg --print-architecture)}
if [ "$ARCH" = arm64 ]; then BIN=build/arm64/mkspread; STRIP=aarch64-linux-gnu-strip; else BIN=build/mkspread; STRIP=strip; fi
VERSION=${VERSION:-$(sed -n "s/^ *ProgramVersion = '\(.*\)';/\1/p" src/version.pas | head -1)}
[ -n "$VERSION" ] || { echo "mkdeb: no version in src/version.pas" >&2; exit 1; }
[ -x "$BIN" ] || { echo "mkdeb: $BIN is not there: run make (make arm64 for ARCH=arm64)" >&2; exit 1; }
command -v dpkg-deb > /dev/null || { echo "mkdeb: dpkg-deb is needed" >&2; exit 1; }
NAME=$(git config user.name 2>/dev/null || echo mkspread)
MAINT=${DEB_MAINTAINER:-"$NAME <$NAME@users.noreply.github.com>"}
STAGE=build/deb-$ARCH
OUT=build/mkspread_${VERSION}_${ARCH}.deb
rm -rf "$STAGE"
make -s install-files BIN="$BIN" DESTDIR="$STAGE" PREFIX=/usr > /dev/null
DOC="$STAGE/usr/share/doc/mkspread"
# no debug symbols; the manual page compressed; the licence as Debian wants it
$STRIP --strip-unneeded "$STAGE/usr/bin/mkspread" 2>/dev/null || true
gzip -9n "$STAGE/usr/share/man/man1/mkspread.1"
# the text mode program was called mkspreadt in 0.10.1 to 0.10.3: the old name still works for now
ln -s mkspread "$STAGE/usr/bin/mkspreadt"
ln -s mkspread.1.gz "$STAGE/usr/share/man/man1/mkspreadt.1.gz"
rm -f "$DOC/COPYING"
cat > "$DOC/copyright" <<'EOT'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: mkspread
Source: https://github.com/mythicalkingdom/mkspread

Files: *
Copyright: 2026 The mkspread authors
License: GPL-3+
 This program is free software: you can redistribute it and/or modify it under the terms of the GNU General Public
 License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any
 later version.
 .
 On Debian systems the full text of the GNU General Public License version 3 is in
 /usr/share/common-licenses/GPL-3.
EOT
{
  echo "mkspread ($VERSION) unstable; urgency=low"
  echo
  echo "  * Release $VERSION. History: github.com/mythicalkingdom/mkspread"
  echo
  echo " -- $MAINT  $(date -R)"
} | gzip -9n > "$DOC/changelog.gz"
# FPC programs are static and not position independent
mkdir -p "$STAGE/usr/share/lintian/overrides"
cat > "$STAGE/usr/share/lintian/overrides/mkspread" <<'EOT'
mkspread: statically-linked-binary [usr/bin/mkspread]
mkspread: hardening-no-pie [usr/bin/mkspread]
EOT
SIZE=$(du -sk "$STAGE" | cut -f1)
mkdir -p "$STAGE/DEBIAN"
cat > "$STAGE/DEBIAN/control" <<EOT
Package: mkspread
Version: $VERSION
Section: math
Priority: optional
Architecture: $ARCH
Installed-Size: $SIZE
Maintainer: $MAINT
Suggests: cups-client
Homepage: https://github.com/mythicalkingdom/mkspread
Description: terminal spreadsheet with classic DOS spreadsheet menus and keys
 mkspread runs in the terminal (also over SSH).  It follows the Release 2 DOS
 spreadsheets: the / menu, the same keys, formulas and @functions, macros with
 recording and step mode, the /Data commands, /Print, windows and context help.
 It reads and writes .WK1 and .WKS worksheet files and imports text and CSV.
 Printing goes through lp (the cups-client package).
EOT
find "$STAGE" -type d -exec chmod 755 {} +
find "$STAGE/usr/share" -type f -exec chmod 644 {} +
fakeroot dpkg-deb --build --root-owner-group "$STAGE" "$OUT" > /dev/null
rm -rf "$STAGE"
# keep the packages of the last 3 versions here (of this architecture), remove older ones
ls build/mkspread_*_"$ARCH".deb | sort -V | head -n -3 | while read -r old; do
  [ "$old" = "$OUT" ] || { rm -f -- "$old"; echo "removed $old"; }
done
echo "$OUT"
dpkg-deb --info "$OUT" | grep -E "Package|Version|Architecture|Installed|Depends|Suggests"
