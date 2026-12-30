#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
xcodebuild -quiet -project App/AgentNotify.xcodeproj -scheme AgentNotify -configuration Release \
  -derivedDataPath build/DerivedData build
rm -rf "build/Agent Notify.app"
ditto "build/DerivedData/Build/Products/Release/Agent Notify.app" "build/Agent Notify.app"
codesign --verify --deep --strict "build/Agent Notify.app"
echo "build/Agent Notify.app"
