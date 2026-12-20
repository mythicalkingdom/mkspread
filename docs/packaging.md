# Packages and installers

The program is a static executable, so a package has nothing to depend on.  Build
everything from the top of the project (after `git submodule update --init`):

| Command | Result | Needs |
|---|---|---|
| `make deb` | `build/mkspread_<version>_amd64.deb` | `dpkg-deb`, `fakeroot` |
| `make arm64` | `build/arm64/mkspreadt` (aarch64 Linux: Raspberry Pi, ARM servers) | the aarch64 cross compiler, `mkrtl/tools/arm64-toolchain.sh` (first run builds the aarch64 units into `~/.local/share/fpc-a64linux`) |
| `make deb-arm64` | `build/mkspread_<version>_arm64.deb` | the same, `aarch64-linux-gnu-strip` |
| `make wincheck` | compile and link for win64 | `MK_WIN64_UNITS`, `MK_WIN64_PACKAGES` |
| `make installer` | `build/win/mkspreadt.exe` and `build/mkspread-<version>-setup.exe` | win64 units (`MK_WIN64_UNITS`, default `~/.local/share/fpc-win64/...`), wine and Inno Setup 6 or 7 (`INNO_ISCC`, `INNO_PREFIX`) |
| `tools/release.sh -n` | tests, both `.deb` files and the installer; nothing is published | all of the above |
| `tools/release.sh` | the same, then the tag `v<version>`, its push and the GitHub release | a clean, pushed `main`, `gh` |

The version is `ProgramVersion` in `src/version.pas`; the scripts read it from there.

## Debian packages
`packaging/mkdeb.sh` (run by `make deb` and `make deb-arm64`) stages `make install-files` under
`/usr`, strips the program, and writes the control file, the copyright file and the changelog.  It
suggests `cups-client` (for printing through `lp`).  `ARCH=arm64` takes the program from `build/arm64`.

## Windows installer
`packaging/windows/mkspread.iss` is the Inno Setup script.  The installer installs `mkspreadt.exe`, the
documents and a start menu entry (the program opens in a console window), and offers to add the folder to the
`PATH` (on by default), to open `.WK1` and `.WKS` files with mkspread (off), and a desktop shortcut (off).  It
installs for the current user by default (no administrator needed).  On Windows configuration is kept in
`%APPDATA%\mkspread\mkspread.conf` and recovery files in `%LOCALAPPDATA%\mkspread`.

Not yet checked: the program itself on a real Windows console.  The installer was built and run under wine
(install, `mkspreadt.exe --version`), and the aarch64 program was only cross-compiled and linked (no ARM machine
or emulator here).  Printing on Windows needs `print-command` in the configuration file.
