#!/bin/bash
#
# Прогон тестов чистой логики без Xcode.
#
# Собирает временный SwiftPM-пакет из файлов, которые не зависят от iOS-специфичных
# фреймворков, и запускает на нём Swift Testing. Нужен, пока на маке стоят только
# Command Line Tools. После установки Xcode тесты запускаются штатно: Cmd+U.
#
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
WORK="${TMPDIR:-/tmp}/cloudwave-logic-tests"

# Файлы без UIKit/AVFoundation/SwiftUI — только их и можно проверить локально.
SOURCES=(
    "CloudWave/App/AppConfig.swift"
    "CloudWave/Core/Models/Track.swift"
    "CloudWave/Core/Models/Release.swift"
    "CloudWave/Core/Models/Playlist.swift"
    "CloudWave/Core/Models/Profile.swift"
    "CloudWave/Core/Player/QueueModel.swift"
    "CloudWave/Core/Utils/TimeFormatter.swift"
)
TESTS=(
    "CloudWaveTests/QueueModelTests.swift"
    "CloudWaveTests/CatalogGroupingTests.swift"
)

rm -rf "$WORK"
mkdir -p "$WORK/Sources/CloudWave" "$WORK/Tests/CloudWaveTests"

for file in "${SOURCES[@]}"; do
    cp "$REPO/$file" "$WORK/Sources/CloudWave/"
done
for file in "${TESTS[@]}"; do
    [ -f "$REPO/$file" ] && cp "$REPO/$file" "$WORK/Tests/CloudWaveTests/"
done

cat > "$WORK/Package.swift" <<'EOF'
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CloudWave",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CloudWave"),
        .testTarget(name: "CloudWaveTests", dependencies: ["CloudWave"]),
    ]
)
EOF

cd "$WORK"
swift test "$@"
