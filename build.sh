#!/bin/bash
set -euo pipefail

APP_NAME="bnotes"
BUILD_DIR="build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
SOURCES_DIR="Sources"

# Clean previous build
rm -rf "$APP_BUNDLE"

# Create app bundle structure
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

# Compile all Swift sources into the executable
swiftc \
    -o "$APP_BUNDLE/Contents/MacOS/$APP_NAME" \
    -module-name bnotes \
    -swift-version 5 \
    -target arm64-apple-macos13.0 \
    -framework AppKit \
    -O \
    "$SOURCES_DIR"/*.swift

# Copy Info.plist
cp Resources/Info.plist "$APP_BUNDLE/Contents/"

# Copy app icon
cp Resources/AppIcon.icns "$APP_BUNDLE/Contents/Resources/"

echo "Built $APP_BUNDLE"
echo "Run with:  open $APP_BUNDLE"
