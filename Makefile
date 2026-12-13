.PHONY: generate test build-macos build-ios build-watchos check

generate:
	xcodegen generate

test:
	swift test --package-path Packages/JotCore

build-macos: generate
	xcodebuild -project Jot.xcodeproj -scheme JotmacOS -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build

build-ios: generate
	xcodebuild -project Jot.xcodeproj -scheme JotiOS -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build

build-watchos: generate
	xcodebuild -project Jot.xcodeproj -scheme JotwatchOS -configuration Debug -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO build

check: test build-macos build-ios build-watchos
