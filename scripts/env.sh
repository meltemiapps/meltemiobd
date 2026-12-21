# Shared paths. Everything a build or a test writes stays in build/ next to the source, on the same disk as the project.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/build"
case "$ROOT" in /Volumes/P310-01/Developer/*) ;; *) [ "${ALLOW_ANY_DISK:-0}" = 1 ] || { echo "Refusing to build outside /Volumes/P310-01/Developer (ALLOW_ANY_DISK=1 overrides)"; exit 1; };; esac
# Xcode reads its caches, logs and preferences from the home folder, so builds get one of their own on this disk.
export CFFIXED_USER_HOME="$BUILD/home" TMPDIR="$BUILD/tmp/" CLANG_MODULE_CACHE_PATH="$BUILD/ModuleCache" SWIFTPM_MODULECACHE_OVERRIDE="$BUILD/ModuleCache"
mkdir -p "$BUILD/logs" "$BUILD/results" "$BUILD/archives" "$TMPDIR" "$CFFIXED_USER_HOME/Library/Caches" "$CFFIXED_USER_HOME/Library/Preferences"
DEVICES="$BUILD/CoreSimulator/Devices"; mkdir -p "$DEVICES"   # simulators of this project only
sim() { xcrun simctl --set "$DEVICES" "$@"; }
XC_PATHS=(-project "$ROOT/MeltemiOBD.xcodeproj" -derivedDataPath "$BUILD/DerivedData" -clonedSourcePackagesDirPath "$BUILD/SourcePackages" -packageCachePath "$BUILD/PackageCache")
