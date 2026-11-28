APP        := NewTerm.app
BUILT      := build/Release/$(APP)
DEST       := /Applications/$(APP)
EXT_ID     := io.github.cch123.NewTerm.FinderSync
VERSION    := $(shell sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' project.yml)
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# Release signing (only needed for `make dist`):
#   TEAM_ID         Apple Developer team identifier
#   SIGN_IDENTITY   code signing identity name
# Notarization uses the developer account signed in to Xcode
# (Xcode > Settings > Accounts); no app-specific password is needed.
SIGN_IDENTITY ?= Developer ID Application
ARCHIVE       := build/NewTerm.xcarchive
NOTARIZED     := build/notarized/$(APP)
DIST_ZIP      := build/NewTerm-$(VERSION).zip
DIST_DMG      := build/NewTerm-$(VERSION).dmg
DMG_ENV       := build/.dmgenv

.PHONY: gen build install uninstall clean archive notarize dmg dist

App/AppIcon.icns: scripts/make-icon.swift
	swift scripts/make-icon.swift $@

gen: App/AppIcon.icns
	# Keep Spotlight from listing build copies of the app next to the installed one.
	@mkdir -p build && touch build/.metadata_never_index
	xcodegen generate

# Local build with ad-hoc signing.
build: gen
	xcodebuild -project NewTerm.xcodeproj -target NewTerm -configuration Release \
		SYMROOT="$(CURDIR)/build" build

# Copies the app to /Applications, enables the Finder extension, opens settings.
install:
	@test -d "$(BUILT)" || $(MAKE) build
	-pkill -x NewTerm
	-pkill -x NewTermFinder
	rm -rf "$(DEST)"
	cp -R "$(BUILT)" "$(DEST)"
	# xcodebuild registers build products with LaunchServices; unregister every
	# copy under build/ so the one in /Applications is the only one Finder sees.
	-find "$(CURDIR)/build" -name "$(APP)" -type d -prune 2>/dev/null | while read -r app; do \
		pluginkit -r "$$app/Contents/PlugIns/NewTermFinder.appex" 2>/dev/null; \
		$(LSREGISTER) -u "$$app"; \
	done
	$(LSREGISTER) -f "$(DEST)"
	pluginkit -a "$(DEST)/Contents/PlugIns/NewTermFinder.appex"
	pluginkit -e use -i $(EXT_ID)
	open "$(DEST)"

uninstall:
	-pluginkit -e ignore -i $(EXT_ID)
	rm -rf "$(DEST)"
	rm -rf "$(HOME)/Library/Application Support/NewTerm"

# Release archive signed with a Developer ID identity and a secure timestamp.
# get-task-allow is not injected, as required for notarization.
archive: gen
	@test -n "$(TEAM_ID)" || { echo "TEAM_ID is required, e.g. make dist TEAM_ID=XXXXXXXXXX"; exit 1; }
	rm -rf "$(ARCHIVE)"
	xcodebuild archive -project NewTerm.xcodeproj -scheme NewTerm -configuration Release \
		-archivePath "$(ARCHIVE)" \
		CODE_SIGN_IDENTITY="$(SIGN_IDENTITY)" DEVELOPMENT_TEAM="$(TEAM_ID)" \
		CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS="--timestamp"
	codesign --verify --deep --strict "$(ARCHIVE)/Products/Applications/$(APP)"

# Uploads the archive to Apple's notary service, waits for the result,
# exports the stapled app, and produces the distributable zip.
notarize:
	rm -rf build/export build/notarized "$(DIST_ZIP)"
	xcodebuild -exportArchive -archivePath "$(ARCHIVE)" \
		-exportOptionsPlist scripts/ExportOptions.plist -exportPath build/export \
		-allowProvisioningUpdates
	@echo "Waiting for notarization..."
	@until xcodebuild -exportNotarizedApp -archivePath "$(ARCHIVE)" \
		-exportPath build/notarized >/dev/null 2>&1; do sleep 20; done
	xcrun stapler validate "$(NOTARIZED)"
	spctl --assess --type execute --verbose=2 "$(NOTARIZED)"
	ditto -c -k --keepParent "$(NOTARIZED)" "$(DIST_ZIP)"
	@echo "Created $(DIST_ZIP)"

# dmgbuild writes the window layout (.DS_Store) directly, without scripting Finder.
$(DMG_ENV)/bin/dmgbuild:
	python3 -m venv "$(DMG_ENV)"
	"$(DMG_ENV)/bin/pip" install --quiet dmgbuild

# Drag-to-install disk image built from the notarized, stapled app.
# The image is signed; the app inside carries the notarization ticket.
dmg: $(DMG_ENV)/bin/dmgbuild
	@test -d "$(NOTARIZED)" || { echo "$(NOTARIZED) not found; run make notarize first"; exit 1; }
	swift scripts/make-dmg-background.swift build/dmg-background.tiff
	rm -f "$(DIST_DMG)"
	"$(DMG_ENV)/bin/dmgbuild" -s scripts/dmg-settings.py \
		-D app="$(CURDIR)/$(NOTARIZED)" \
		-D background="$(CURDIR)/build/dmg-background.tiff" \
		-D icon="$(CURDIR)/App/AppIcon.icns" \
		"NewTerm" "$(DIST_DMG)"
	codesign --sign "$(SIGN_IDENTITY)" --timestamp "$(DIST_DMG)"
	codesign --verify --verbose=2 "$(DIST_DMG)"
	@echo "Created $(DIST_DMG)"

dist: archive notarize dmg

clean:
	rm -rf build NewTerm.xcodeproj
