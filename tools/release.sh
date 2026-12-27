#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Build everything for a release on this machine and publish it on GitHub:
#   tools/release.sh -n    dry run: test, build the .deb files (amd64, arm64) and the Windows installer, publish nothing
#   tools/release.sh       the same, then tag v<VERSION>, push the tag and create the GitHub release with the three files
# VERSION is ProgramVersion in src/version.pas.  Run it from a clean main that has been pushed.  Needs what `make deb-arm64`
# (the aarch64 cross compiler, mkrtl/tools/arm64-toolchain.sh) and `make installer` (wine, Inno Setup, the win64 units:
# MK_WIN64_UNITS) need, fakeroot and dpkg-deb, and the `gh` command (logged in).
set -e
cd "$(dirname "$0")/.."
DRY=no
[ "$1" = "-n" ] && DRY=yes
VERSION=$(sed -n "s/^ *ProgramVersion = '\(.*\)';/\1/p" src/version.pas | head -1)
[ -n "$VERSION" ] || { echo "no ProgramVersion in src/version.pas"; exit 1; }
TAG=v$VERSION
AMD=build/mkspread_${VERSION}_amd64.deb
ARM=build/mkspread_${VERSION}_arm64.deb
SETUP=build/mkspread-${VERSION}-setup.exe

if [ "$DRY" = no ]; then
  command -v gh > /dev/null || { echo "the gh command is needed"; exit 1; }
  [ "$(git rev-parse --abbrev-ref HEAD)" = main ] || { echo "not on main"; exit 1; }
  [ -z "$(git status --porcelain | grep -v '^??')" ] || { echo "uncommitted changes: commit them first"; exit 1; }
  git fetch -q origin main --tags
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "main is not the same as origin/main: push (or pull) first"; exit 1; }
  if git rev-parse -q --verify "refs/tags/$TAG" > /dev/null; then echo "tag $TAG exists: bump ProgramVersion in src/version.pas"; exit 1; fi
  if git submodule status | grep -q '^[-+U]'; then echo "a submodule is not at its pinned commit (git submodule update --init --recursive)"; exit 1; fi
fi

echo "== version $VERSION ($TAG)"
make test > build/release-test.log 2>&1 || { tail -20 build/release-test.log; echo "the tests failed"; exit 1; }
if grep -qE "FAIL" build/release-test.log; then grep -E "FAIL" build/release-test.log | head; echo "the tests have failures"; exit 1; fi
tail -3 build/release-test.log
rm -f "$AMD" "$ARM" "$SETUP"
make deb > build/release-deb.log 2>&1 || { tail -20 build/release-deb.log; exit 1; }
make deb-arm64 >> build/release-deb.log 2>&1 || { tail -20 build/release-deb.log; exit 1; }
make installer > build/release-win.log 2>&1 || { tail -20 build/release-win.log; exit 1; }
for f in "$AMD" "$ARM" "$SETUP"; do [ -f "$f" ] || { echo "missing $f"; exit 1; }; done
for f in "$AMD" "$ARM"; do
  [ "$(dpkg-deb -f "$f" Version)" = "$VERSION" ] || { echo "$f has the wrong version"; exit 1; }
done
ls -l "$AMD" "$ARM" "$SETUP"

if [ "$DRY" = yes ]; then echo "dry run: nothing published"; exit 0; fi
git tag -a "$TAG" -m "mkspread $VERSION"
git push origin "$TAG"
gh release create "$TAG" "$AMD" "$ARM" "$SETUP" --title "$TAG" --generate-notes
echo "published $TAG"
