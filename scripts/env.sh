# SPDX-License-Identifier: GPL-3.0-or-later
# Shared paths. Everything a build or a test writes goes to the P310-01 SSD.
DEV=/Volumes/P310-01/Developer
mount | grep -q ' on /Volumes/P310-01 ' || { echo "The P310-01 SSD is not mounted"; exit 1; }
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$DEV/.build"; DERIVED="$DEV/.derivedData"
LOGS="$BUILD/helios-logs"; SIM_DEVICES="$DEV/CoreSimulator/Devices"; SPM="$BUILD/helios-spm"
mkdir -p "$BUILD" "$DERIVED" "$LOGS" "$SPM" "$BUILD/helios-tmp"
export TMPDIR="$BUILD/helios-tmp/" CLANG_MODULE_CACHE_PATH="$DERIVED/ModuleCache"
sim() { xcrun simctl --set "$SIM_DEVICES" "$@"; }
XC=(-project "$ROOT/HeliosFlow.xcodeproj" -scheme HeliosFlow -derivedDataPath "$DERIVED" -clonedSourcePackagesDirPath "$SPM" -packageCachePath "$SPM/cache")
problems() { grep -E "(error|warning): " "$1" | grep -v appintentsmetadataprocessor | sort -u | cut -c1-300; }
