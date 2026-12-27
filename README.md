# mkspread

A terminal spreadsheet for people who know the classic DOS spreadsheets:
same screen layout, same `/` menu, same keystrokes.  The program is `mkspread` (it was
`mkspreadt` in 0.10.1 to 0.10.3; the Debian package keeps that name as a link for now; the graphical
spreadsheet is [mkcalc](https://github.com/mythicalkingdom/mkcalc)).  Reads and writes
`.WK1` / `.WKS` files.  GPL-3.0-or-later.

![The worksheet screen](docs/images/worksheet.png)

![A menu open](docs/images/menu.png)

![Help](docs/images/help.png)

(The screenshots are made by `tools/screenshot.py` from the real program.)

Status: **0.10.8**.  Working: formulas and the `@function` library, editing
commands, range names, titles, windows, worksheet files (`.WK1`, `.WKS`, text
import), macros with recording and step mode, the `/Data` commands, `/Print`
(to a file or through `lp`), context help (F1), F4 and pointing in formulas,
recovery file and autosave (`docs/config.md`).  Not yet: `.XLS`, graphs (by design).  Packages: `make deb` and
`make deb-arm64` (Debian, amd64 and aarch64), `make installer` (Windows, Inno Setup under wine); see
`docs/packaging.md`.  The Windows and aarch64 builds compile and link but have not been run on real hardware.  Behaviour not yet verified
against the original is listed in `docs/compat-notes.md`; sources are in
`docs/SOURCES.md`.

To check the engine against the original program, `make testsheet` writes
`private-samples/MKTEST.WK1`: open it in 1-2-3, recalculate, and read the
number of differences in A3.

`make macrosheet` writes `private-samples/MACROS.WK1` the same way for the macro
interpreter: press Alt-R in 1-2-3 and read the differences in A3.

The file layer is tested against real files: if a `private-samples/` folder
(git-ignored) holds `.WK1` files, `make test` loads each one, checks every
formula re-encodes byte for byte and recalculates to the stored value, and
round-trips the file.

    git submodule update --init --recursive   once, after cloning: fetches mkrtl, mktui and mksheet
    make          build to build/mkspread
    make install  install to /usr/local (PREFIX=, DESTDIR= work); make uninstall
    make demo     run with a sample sheet
    make test     unit tests + end-to-end screen tests
    ./build/mkspread --help

Layout: `src/` the units of the terminal program (`session`, `controller`, `view`, `terminal`, `macro`, the menus and
the `cmd*` commands, `config`, `recovery`, ...), `tests/`, `docs/`, `packaging/`, `tools/`, `build/` (output), and three git
submodules: `mksheet/` (the spreadsheet engine: sheet, formulas, calculation, formats, @functions, /Data operations, WK1,
text import, print pages; shared with the GUI program mkcalc), `mkrtl/` (operating system layer) and `mktui/` (the text UI
library).  See `docs/keys.md` for key mapping.
