VERSION := dev
ifneq ($(wildcard .git),)
    VERSION := $(shell git describe --abbrev=6 --always --tags --dirty 2>/dev/null || echo dev)
endif
export PATH := /cygdrive/c/Hwdev/sjasmplus:/cygdrive/e/Emulation/ZX Spectrum/Emuls/UnrealSpeccy:${PATH}
SJASMPLUS ?= sjasmplus
PYTHON ?= $(if $(wildcard /cygdrive/c/Dev/Python312/python.exe),/cygdrive/c/Dev/Python312/python.exe,python3)
EMULATOR ?= unreal
SJOPTS = --nologo --fullpath --outprefix=build/ -DVERSION_DEF=\"${VERSION}\"
-include Makefile.local

.PHONY: all clean run test
all:
	@mkdir -p build
	"$(SJASMPLUS)" $(SJOPTS) --lst=build/main.lst --sym=build/main.sym --sld=build/main.sld --exp=build/main.exp src/main.asm
	"$(SJASMPLUS)" $(SJOPTS) --lst=build/build.lst src/build.asm

clean:
	rm -rf build/ .tmp/

run: all
	"$(EMULATOR)" build/main.trd

test: all
	"$(SJASMPLUS)" $(SJOPTS) -DTEST_DEVICE --sym=build/test.sym src/main.asm
	"$(PYTHON)" tests/test.py
