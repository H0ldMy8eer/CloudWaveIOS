#!/bin/bash
# Проверка типов доступными Command Line Tools, пока не установлен Xcode.
# Проверяет только код без iOS-специфичных API (UIKit, AVAudioSession, Liquid Glass).
set -o pipefail
cd "$(dirname "$0")/.." || exit 1
SDK=$(xcrun --show-sdk-path) || exit 1
swiftc -typecheck -swift-version 6 -sdk "$SDK" "$@" 2>&1
