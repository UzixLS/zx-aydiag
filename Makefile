VERSION := dev
ifneq ($(wildcard .git),)
    VERSION := $(shell git describe --abbrev=6 --always --tags --exclude=nightly --dirty 2>/dev/null || echo dev)
endif
SJASMPLUS ?= sjasmplus
PYTHON ?= python3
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
