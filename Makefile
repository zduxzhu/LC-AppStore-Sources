THEOS ?= $(HOME)/theos
SDK := $(shell xcrun --sdk iphoneos --show-sdk-path)
CLANG := $(shell xcrun --sdk iphoneos --find clang)
TARGET := arm64-apple-ios15.0
OUTPUT := build/LC-AppStore-Sources.dylib
SOURCE := Sources/LCAppStoreSourcesHook.m

.PHONY: all clean

all: $(OUTPUT)

$(OUTPUT): $(SOURCE)
	mkdir -p build
	$(CLANG) -target $(TARGET) -isysroot $(SDK) -fobjc-arc -dynamiclib \
		-framework Foundation -framework UIKit -framework CoreGraphics -framework QuartzCore \
		-install_name @rpath/LC-AppStore-Sources.dylib \
		$(SOURCE) -o $(OUTPUT)

clean:
	rm -rf build
# Trigger a fresh CI build after the linker framework fix.
