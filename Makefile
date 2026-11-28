APP        := NewTerm.app
BUILT      := build/Release/$(APP)
DEST       := /Applications/$(APP)
EXT_ID     := io.github.cch123.NewTerm.FinderSync
VERSION    := $(shell sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' project.yml)
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# Release signing (only needed for `make dist`):
#   TEAM_ID         Apple Developer team identifier
#   SIGN_IDENTITY   code signing identity name
#   NOTARY_PROFILE  keychain profile created with `xcrun notarytool store-credentials`
SIGN_IDENTITY  ?= Developer ID Application
NOTARY_PROFILE ?= newterm-notary
DIST_ZIP       := build/NewTerm-$(VERSION).zip

.PHONY: gen build install uninstall clean signed notarize dist

App/AppIcon.icns: scripts/make-icon.swift
	swift scripts/make-icon.swift $@

gen: App/AppIcon.icns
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
	# xcodebuild registers the build product with LaunchServices; unregister it
	# so the copy in /Applications is the one Finder loads.
	-pluginkit -r "$(CURDIR)/$(BUILT)/Contents/PlugIns/NewTermFinder.appex"
	-$(LSREGISTER) -u "$(CURDIR)/$(BUILT)"
	$(LSREGISTER) -f "$(DEST)"
	pluginkit -a "$(DEST)/Contents/PlugIns/NewTermFinder.appex"
	pluginkit -e use -i $(EXT_ID)
	open "$(DEST)"

uninstall:
	-pluginkit -e ignore -i $(EXT_ID)
	rm -rf "$(DEST)"
	rm -rf "$(HOME)/Library/Application Support/NewTerm"

# Release build signed with a Developer ID identity and a secure timestamp.
# get-task-allow is not injected, as required for notarization.
signed: gen
	@test -n "$(TEAM_ID)" || { echo "TEAM_ID is required, e.g. make signed TEAM_ID=XXXXXXXXXX"; exit 1; }
	xcodebuild -project NewTerm.xcodeproj -target NewTerm -configuration Release \
		SYMROOT="$(CURDIR)/build" \
		CODE_SIGN_IDENTITY="$(SIGN_IDENTITY)" DEVELOPMENT_TEAM="$(TEAM_ID)" \
		CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS="--timestamp" \
		clean build
	codesign --verify --deep --strict --verbose=2 "$(BUILT)"

# Submits the signed app to Apple's notary service, staples the ticket,
# and produces the distributable zip.
notarize:
	rm -f build/notarize.zip "$(DIST_ZIP)"
	ditto -c -k --keepParent "$(BUILT)" build/notarize.zip
	xcrun notarytool submit build/notarize.zip --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple "$(BUILT)"
	ditto -c -k --keepParent "$(BUILT)" "$(DIST_ZIP)"
	rm -f build/notarize.zip
	spctl --assess --type execute --verbose=2 "$(BUILT)"
	@echo "Created $(DIST_ZIP)"

dist: signed notarize

clean:
	rm -rf build NewTerm.xcodeproj
