# SPDX-FileCopyrightText: 2026 Martin Paljak
# SPDX-License-Identifier: BSD-2-Clause
#
# make          build build/Release/SSHAskpass.app, signed ad hoc
# make TEAMID=XXXXXXXXXX   signed with the Developer ID Application
#               certificate of that team, with a secure timestamp, as
#               notarization needs
# make install  copy the app to /Applications (same TEAMID rules)
# make zip      pack the app into build/SSHAskpass.zip (same TEAMID rules)
# make notarize zip, notarize with Apple, staple, zip again (needs TEAMID
#               and a notarytool keychain profile, NOTARY=notary)
# make cask     set version and sha256 in Casks/ssh-askpass-mac.rb from the
#               app and build/SSHAskpass.zip; upload that same zip
# make verify   check the signature and show the designated requirement
# make reuse    check SPDX license and copyright information (reuse lint)
# make clean

APP = build/Release/SSHAskpass.app
DEST = /Applications
NOTARY = notary
VERSION = $(shell /usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$(APP)/Contents/Info.plist")

# The keychain remembers "Always Allow" by the designated requirement. Ad hoc,
# that is the hash of this build; signed, it is the bundle ID and the team ID,
# so it lasts across rebuilds.
ifdef TEAMID
SIGNING = CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=$(TEAMID) \
	CODE_SIGN_IDENTITY="Developer ID Application" \
	OTHER_CODE_SIGN_FLAGS=--timestamp
endif

# xcodebuild needs full Xcode, also when xcode-select points to the CLT.
ifneq (,$(findstring CommandLineTools,$(shell xcode-select -p 2>/dev/null)))
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer
endif

.PHONY: all build install zip notarize cask verify reuse clean

all: build

build:
	xcodebuild -project ssh-askpass.xcodeproj -configuration Release SYMROOT=build $(SIGNING)

install: build
	rm -rf "$(DEST)/SSHAskpass.app"
	ditto "$(APP)" "$(DEST)/SSHAskpass.app"

zip: build
	ditto -c -k --keepParent "$(APP)" build/SSHAskpass.zip

notarize: zip
	xcrun notarytool submit build/SSHAskpass.zip --keychain-profile $(NOTARY) --wait
	xcrun stapler staple "$(APP)"
	ditto -c -k --keepParent "$(APP)" build/SSHAskpass.zip

cask: build/SSHAskpass.zip
	sed -i '' -e 's/^  version ".*"/  version "$(VERSION)"/' \
		-e "s/^  sha256 \".*\"/  sha256 \"$$(shasum -a 256 build/SSHAskpass.zip | cut -d' ' -f1)\"/" \
		Casks/ssh-askpass-mac.rb

verify:
	codesign --verify --strict --verbose=2 "$(APP)"
	codesign --display --verbose=2 "$(APP)" 2>&1 | grep -E '^(Authority|TeamIdentifier|Timestamp|Signature|CodeDirectory)'
	codesign --display --requirements - "$(APP)" 2>&1 | grep designated

reuse:
	reuse --no-multiprocessing lint

clean:
	rm -rf build
