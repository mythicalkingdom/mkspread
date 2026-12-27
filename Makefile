FPC   = fpc
MKRTL = mkrtl/src
MKTUI = mktui/src
MKSHEET = mksheet/src
FLAGS = -Mobjfpc -Sh -O2 -Fusrc -Fu$(MKRTL) -Fu$(MKTUI) -Fu$(MKSHEET) -Fi$(MKRTL) -Fi$(MKTUI) -FEbuild -FUbuild
SRCS  = $(wildcard src/*.pas) $(wildcard $(MKRTL)/*.pas) $(wildcard $(MKTUI)/*.pas) $(wildcard $(MKSHEET)/*.pas)

ifeq ($(wildcard $(MKRTL)/MKB.Def),)
$(error mkrtl, mktui and mksheet are git submodules: run 'git submodule update --init --recursive')
endif
ifeq ($(wildcard $(MKSHEET)/uSheet.pas),)
$(error mkrtl, mktui and mksheet are git submodules: run 'git submodule update --init --recursive')
endif

all: build/mkspread

build/mkspread: $(SRCS)
	$(FPC) $(FLAGS) src/mkspread.pas

build/test_core: $(SRCS) tests/test_core.pas
	$(FPC) $(FLAGS) tests/test_core.pas

build/make_testsheet: $(SRCS) tests/make_testsheet.pas
	$(FPC) $(FLAGS) tests/make_testsheet.pas

testsheet: build/make_testsheet
	mkdir -p private-samples
	./build/make_testsheet private-samples/MKTEST.WK1
	for n in 1 2 3 4 5 6 7 8 9; do ./build/make_testsheet private-samples/MKT$$n.WK1 $$n > /dev/null; done

build/make_macrosheet: $(SRCS) tests/make_macrosheet.pas
	$(FPC) $(FLAGS) tests/make_macrosheet.pas

build/make_datasheet: $(SRCS) tests/make_datasheet.pas
	$(FPC) $(FLAGS) tests/make_datasheet.pas

datasheet: build/make_datasheet
	mkdir -p private-samples
	./build/make_datasheet private-samples/DATA.WK1

macrosheet: build/make_macrosheet
	mkdir -p private-samples
	./build/make_macrosheet private-samples/MACROS.WK1

run: all
	./build/mkspread

demo: all
	./build/mkspread --demo

# the spreadsheet layer has its own tests (and the corpus of real .WK1 files in private-samples/)
test: build/test_core all
	$(MAKE) -C mksheet test SAMPLES=$(abspath private-samples)
	./build/test_core
	python3 tests/ui_test.py

# 64-bit ARM Linux (Raspberry Pi, ARM servers): cross-compiled and linked with mkrtl's toolchain script
# (needs the aarch64 cross compiler, see mkrtl/tools/arm64-toolchain.sh); run the programs on an ARM machine
arm64:
	mkdir -p build/arm64/o
	$(MKRTL)/../tools/arm64-fpc.sh -Mobjfpc -Sh -Fusrc -Fu$(MKTUI) -Fu$(MKSHEET) -Fi$(MKTUI) -FEbuild/arm64 -FUbuild/arm64/o src/mkspread.pas

# Debian packages: build/mkspread_<version>_amd64.deb and _arm64.deb
deb: all
	packaging/mkdeb.sh

deb-arm64: arm64
	ARCH=arm64 packaging/mkdeb.sh

# the Windows program and its installer (wine and Inno Setup on this machine): build/mkspread-<version>-setup.exe
installer:
	tools/mkwininstall.sh

# compile (and link) for 64-bit Windows with mkrtl's cross-compiler script; needs MK_WIN64_UNITS
# (the win64 units of the run-time library) and the win64 FPC packages in MK_WIN64_PACKAGES
wincheck:
	mkdir -p build/win
	$(MKRTL)/../tools/winfpc.sh -Mobjfpc -Sh -Fu$(MKTUI) -Fu$(MKSHEET) -Fi$(MKTUI) -Fu$(MK_WIN64_PACKAGES)/rtl-generics/src -Fi$(MK_WIN64_PACKAGES)/rtl-generics/src -FEbuild/win src/mkspread.pas

clean:
	find build -mindepth 1 -maxdepth 1 ! -name '*.deb' -exec rm -rf {} +
	touch build/.gitkeep

PREFIX  ?= /usr/local
BINDIR  ?= $(PREFIX)/bin
MANDIR  ?= $(PREFIX)/share/man
DOCDIR  ?= $(PREFIX)/share/doc/mkspread

BIN ?= build/mkspread

install: all install-files

# only the copying (the packaging scripts use it with BIN=build/arm64/mkspread)
install-files:
	install -d $(DESTDIR)$(BINDIR) $(DESTDIR)$(MANDIR)/man1 $(DESTDIR)$(DOCDIR)
	install -m 755 $(BIN) $(DESTDIR)$(BINDIR)/mkspread
	install -m 644 docs/mkspread.1 $(DESTDIR)$(MANDIR)/man1/mkspread.1
	install -m 644 README.md COPYING docs/*.md $(DESTDIR)$(DOCDIR)/

uninstall:
	rm -f $(DESTDIR)$(BINDIR)/mkspread $(DESTDIR)$(MANDIR)/man1/mkspread.1
	rm -rf $(DESTDIR)$(DOCDIR)

.PHONY: all run demo test testsheet macrosheet datasheet printsheet clean install install-files uninstall arm64 deb deb-arm64 installer wincheck

build/make_printsheet: $(SRCS) tests/make_printsheet.pas
	$(FPC) $(FLAGS) tests/make_printsheet.pas

printsheet: build/make_printsheet
	mkdir -p private-samples
	./build/make_printsheet private-samples/PRINT.WK1 private-samples/printexp
