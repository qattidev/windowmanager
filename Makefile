APP_NAME := WindowManager
EXECUTABLE_NAME := WindowManagerApp
BUNDLE_ID := com.johannessarpola.windowmanager
CONFIG ?= release
BUILD_DIR := build
APP_BUNDLE := $(BUILD_DIR)/$(APP_NAME).app

.PHONY: build test app run reset-tcc clean

build:
	swift build

test:
	swift test

app:
	swift build -c $(CONFIG)
	@BIN_DIR=$$(swift build -c $(CONFIG) --show-bin-path); \
	rm -rf "$(APP_BUNDLE)"; \
	mkdir -p "$(APP_BUNDLE)/Contents/MacOS"; \
	cp "$$BIN_DIR/$(EXECUTABLE_NAME)" "$(APP_BUNDLE)/Contents/MacOS/$(EXECUTABLE_NAME)"; \
	chmod +x "$(APP_BUNDLE)/Contents/MacOS/$(EXECUTABLE_NAME)"; \
	cp Resources/Info.plist "$(APP_BUNDLE)/Contents/Info.plist"; \
	codesign --force --deep --sign - "$(APP_BUNDLE)"

run: app
	open "$(APP_BUNDLE)"

reset-tcc:
	tccutil reset Accessibility $(BUNDLE_ID)

clean:
	rm -rf "$(BUILD_DIR)"
	swift package clean
