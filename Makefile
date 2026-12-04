APP_NAME := WindowManager
EXECUTABLE_NAME := WindowManagerApp
BUNDLE_ID := com.johannessarpola.windowmanager
CONFIG ?= release
BUILD_DIR := build
APP_BUNDLE := $(BUILD_DIR)/$(APP_NAME).app
ICON_SET := $(BUILD_DIR)/AppIcon.iconset
ICON_FILE := Resources/AppIcon.icns
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
DEFAULT_INSTALL_DIR := $(shell if [ -w "/Applications" ]; then echo "/Applications"; else echo "$(HOME)/Applications"; fi)
INSTALL_DIR ?= $(DEFAULT_INSTALL_DIR)
INSTALLED_APP := $(INSTALL_DIR)/$(APP_NAME).app

CLT_PD_DIR := /Library/Developer/CommandLineTools/usr/lib/swift/pm/ManifestAPI/PackageDescription.swiftmodule
CLT_PRIVATE_IFACE := $(CLT_PD_DIR)/arm64-apple-macos.private.swiftinterface
CLT_PUBLIC_IFACE := $(CLT_PD_DIR)/arm64-apple-macos.swiftinterface
MANIFEST_VFS := $(CURDIR)/$(BUILD_DIR)/clt-manifest-fix.yaml
MANIFEST_CACHE := $(CURDIR)/$(BUILD_DIR)/manifest-module-cache

ifneq ($(wildcard $(CLT_PRIVATE_IFACE)),)
SWIFT_MANIFEST_FLAGS := --disable-sandbox -Xbuild-tools-swiftc -vfsoverlay -Xbuild-tools-swiftc "$(MANIFEST_VFS)" -Xbuild-tools-swiftc -module-cache-path -Xbuild-tools-swiftc "$(MANIFEST_CACHE)"
MANIFEST_PREREQ := $(MANIFEST_VFS)
else
SWIFT_MANIFEST_FLAGS := --disable-sandbox
MANIFEST_PREREQ :=
endif

CLT_TESTING_PLUGINS := /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
ifneq ($(wildcard $(CLT_TESTING_PLUGINS)),)
SWIFT_TEST_FLAGS := -Xswiftc -plugin-path -Xswiftc "$(CLT_TESTING_PLUGINS)"
else
SWIFT_TEST_FLAGS :=
endif

.PHONY: build test icon app install uninstall run reset-tcc clean

$(MANIFEST_VFS):
	@mkdir -p "$(BUILD_DIR)" "$(MANIFEST_CACHE)"
	@printf '{\n  "version": 0,\n  "case-sensitive": "false",\n  "roots": [\n    {\n      "name": "%s",\n      "type": "directory",\n      "contents": [\n        {\n          "name": "arm64-apple-macos.private.swiftinterface",\n          "type": "file",\n          "external-contents": "%s"\n        }\n      ]\n    }\n  ]\n}\n' "$(CLT_PD_DIR)" "$(CLT_PUBLIC_IFACE)" > "$(MANIFEST_VFS)"

build: $(MANIFEST_PREREQ)
	swift build $(SWIFT_MANIFEST_FLAGS)

test: $(MANIFEST_PREREQ)
	swift test $(SWIFT_MANIFEST_FLAGS) $(SWIFT_TEST_FLAGS)

icon:
	swift Scripts/GenerateAppIcon.swift "$(ICON_SET)"
	iconutil -c icns "$(ICON_SET)" -o "$(ICON_FILE)"

app: $(MANIFEST_PREREQ)
	swift build -c $(CONFIG) $(SWIFT_MANIFEST_FLAGS)
	@BIN_DIR=$$(swift build -c $(CONFIG) $(SWIFT_MANIFEST_FLAGS) --show-bin-path); \
	rm -rf "$(APP_BUNDLE)"; \
	mkdir -p "$(APP_BUNDLE)/Contents/MacOS" "$(APP_BUNDLE)/Contents/Resources"; \
	cp "$$BIN_DIR/$(EXECUTABLE_NAME)" "$(APP_BUNDLE)/Contents/MacOS/$(EXECUTABLE_NAME)"; \
	chmod +x "$(APP_BUNDLE)/Contents/MacOS/$(EXECUTABLE_NAME)"; \
	cp Resources/Info.plist "$(APP_BUNDLE)/Contents/Info.plist"; \
	cp "$(ICON_FILE)" "$(APP_BUNDLE)/Contents/Resources/AppIcon.icns"; \
	codesign --force --deep --sign - "$(APP_BUNDLE)"

install: app
	@pkill -x "$(EXECUTABLE_NAME)" 2>/dev/null || true
	mkdir -p "$(INSTALL_DIR)"
	rm -rf "$(INSTALLED_APP)"
	cp -R "$(APP_BUNDLE)" "$(INSTALLED_APP)"
	touch "$(INSTALLED_APP)"
	"$(LSREGISTER)" -f "$(INSTALLED_APP)" 2>/dev/null || true
	codesign --verify --deep --strict "$(INSTALLED_APP)"
	@echo "Installed $(APP_NAME) to $(INSTALLED_APP)"
	@echo "Launch with: open \"$(INSTALLED_APP)\""

uninstall:
	@pkill -x "$(EXECUTABLE_NAME)" 2>/dev/null || true
	rm -rf "$(INSTALLED_APP)"
	@echo "Removed $(INSTALLED_APP)"

run: app
	open "$(APP_BUNDLE)"

reset-tcc:
	tccutil reset Accessibility $(BUNDLE_ID)

clean:
	swift package clean $(SWIFT_MANIFEST_FLAGS) 2>/dev/null || rm -rf .build
	rm -rf "$(BUILD_DIR)"
