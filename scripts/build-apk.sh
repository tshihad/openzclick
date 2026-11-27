#!/usr/bin/env bash
# Build the openzclick Android APK from source.
#
# Usage: scripts/build-apk.sh [--debug] [--split] [--skip-tests] [--skip-analyze]
#
#   --debug         build a debug APK instead of a release one
#   --split         build one APK per CPU architecture (smaller files)
#   --skip-tests    do not run `flutter test` before building
#   --skip-analyze  do not run `flutter analyze` before building
#
# Requirements: Flutter SDK on PATH (the CI uses 3.47.9) and JDK 17.
# Output is copied to dist/ at the repository root.
set -euo pipefail

mode=release
split=0
run_tests=1
run_analyze=1

for arg in "$@"; do
  case "$arg" in
    --debug) mode=debug ;;
    --split) split=1 ;;
    --skip-tests) run_tests=0 ;;
    --skip-analyze) run_analyze=0 ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg (see --help)" >&2; exit 2 ;;
  esac
done

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_dir="$repo_root/app"
dist_dir="$repo_root/dist"

die() { echo "error: $*" >&2; exit 1; }

command -v flutter >/dev/null 2>&1 \
  || die "flutter not found on PATH. Install it: https://docs.flutter.dev/get-started/install"
command -v java >/dev/null 2>&1 \
  || die "java not found on PATH. Install JDK 17 (e.g. Temurin) and set JAVA_HOME."

java_major="$(java -version 2>&1 | sed -nE 's/.*version "([0-9]+).*/\1/p' | head -n1)"
if [[ -n "$java_major" && "$java_major" -lt 17 ]]; then
  die "JDK 17 or newer required, found Java $java_major"
fi

echo "==> Flutter: $(flutter --version 2>/dev/null | head -n1)"
cd "$app_dir"

echo "==> flutter pub get"
flutter pub get

if [[ $run_analyze -eq 1 ]]; then
  echo "==> flutter analyze"
  flutter analyze
fi

if [[ $run_tests -eq 1 ]]; then
  echo "==> flutter test"
  flutter test
fi

build_args=(build apk "--$mode")
[[ $split -eq 1 ]] && build_args+=(--split-per-abi)

echo "==> flutter ${build_args[*]}"
flutter "${build_args[@]}"

out_dir="$app_dir/build/app/outputs/flutter-apk"
mkdir -p "$dist_dir"
shopt -s nullglob
apks=("$out_dir"/app-*"$mode".apk)
[[ ${#apks[@]} -gt 0 ]] || die "no APK produced in $out_dir"

echo "==> Copying to $dist_dir"
for apk in "${apks[@]}"; do
  name="$(basename "$apk")"
  dest="$dist_dir/openzclick-${name#app-}"
  cp "$apk" "$dest"
  if command -v sha256sum >/dev/null 2>&1; then
    (cd "$dist_dir" && sha256sum "$(basename "$dest")")
  fi
done

echo "==> Done:"
ls -lh "$dist_dir"/openzclick-*"$mode".apk
