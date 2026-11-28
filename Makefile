APP_NAME := YovaFlash
BUNDLE_ID := local.yova.flash
PKG_ID := local.yova.flash.pkg
VERSION := 1.0
MACOS_MIN := 12.0

CC := xcrun clang
CFLAGS := -fobjc-arc -fblocks -Wall -Wextra -Werror -mmacosx-version-min=$(MACOS_MIN)
FRAMEWORKS := -framework AppKit -framework Foundation -framework CoreBluetooth -framework QuartzCore

BUILD := build
APP := $(BUILD)/$(APP_NAME).app
EXE := $(APP)/Contents/MacOS/$(APP_NAME)

SOURCES := $(wildcard src/*.m)
HEADERS := $(wildcard src/*.h)

export APP_NAME
export BUNDLE_ID
export PKG_ID
export VERSION

.PHONY: all check package clean

all: $(EXE)

$(BUILD):
	mkdir -p $(BUILD)

$(EXE): $(SOURCES) $(HEADERS) resources/Info.plist | $(BUILD)
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"
	$(CC) $(CFLAGS) $(FRAMEWORKS) $(SOURCES) -o $@
	cp resources/Info.plist "$(APP)/Contents/Info.plist"
	@if [ -f resources/AppIcon.icns ]; then cp resources/AppIcon.icns "$(APP)/Contents/Resources/AppIcon.icns"; fi

# Offline checks only: no scan, no connection, no pairing, no erase.
check: all
	./$(EXE) --selftest
	./$(EXE) --check

package: all
	bash scripts/package.sh

clean:
	rm -rf $(BUILD)
