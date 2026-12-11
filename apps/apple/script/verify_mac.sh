#!/usr/bin/env bash
# Personal-fork Mac verification. The opt-in manifest profile removes other
# client targets before --build-tests, rather than only filtering test execution.
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

usage() {
  cat <<'EOF'
Usage: script/verify_mac.sh [--core] [--filter REGEX] [--system-locale] [--print-scope]
  --core           Also run the standalone shared core package's full suite.
  --filter REGEX   Select XCTest and Swift Testing cases within the Mac scope.
  --system-locale  Run Swift Testing with the device locale instead of en_US.
  --print-scope    Print the scoped package manifest as JSON; build/test nothing.
Default: build Mac targets and tests, compile catalogs, run XCTest and Swift Testing.
Swift Testing uses process-only -AppleLocale en_US -AppleLanguages '(en)'.
EOF
}

RUN_CORE=0
SYSTEM_LOCALE=0
PRINT_SCOPE=0
FILTER=()
HAS_FILTER=0
while (( $# )); do
  case "$1" in
    --core) RUN_CORE=1; shift ;;
    --system-locale) SYSTEM_LOCALE=1; shift ;;
    --print-scope) PRINT_SCOPE=1; shift ;;
    --filter)
      [[ $# -ge 2 && -n "$2" ]] || { echo "verify_mac: --filter requires a regex" >&2; exit 2; }
      FILTER=(--filter "$2"); HAS_FILTER=1; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "verify_mac: unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done
[[ "$(uname -s)" == Darwin ]] || { echo "verify_mac: macOS is required" >&2; exit 2; }
JOBS="${LORVEX_JOBS:-4}"
[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "verify_mac: LORVEX_JOBS must be positive" >&2; exit 2; }
# The manifest reads test sources to determine exclusions; reevaluate it on
# each invocation so adding or changing a client import cannot leave stale scope.
export LORVEX_VERIFY_MAC_ONLY=1
if (( PRINT_SCOPE )); then
  exec swift package --manifest-cache none dump-package
fi

echo "==> Mac profile: desktop app, MCP, Mac widgets and shared services"
swift build --manifest-cache none -j "$JOBS" --build-tests
BIN_DIR="$(swift build --manifest-cache none --show-bin-path)"
./script/compile_xcstrings.sh "$BIN_DIR"
MATCHED=0
run_tests() {
  local status=0
  local output
  if (( ! HAS_FILTER )); then
    "$@"
    return
  fi
  output="$(mktemp -t lorvex-mac-tests)"
  if "$@" 2>&1 | tee "$output"; then
    # SwiftPM reports an empty XCTest selection as a warning with status 0;
    # Swift Testing reports the same condition with status 69.
    if ! grep -qx 'warning: No matching test cases were run' "$output"; then
      MATCHED=1
    fi
  else
    status=${PIPESTATUS[0]}
    (( status != 0 )) || status=1
  fi
  rm -f "$output"
  if (( status == 0 )); then
    return
  elif (( HAS_FILTER && status == 69 )); then
    # Swift Testing uses 69 for no matches. A filter may belong only to
    # another bundle; require a successful match across the whole scoped run.
    echo "==> No matching cases in this test component"
  else
    return "$status"
  fi
}
run_tests swift test --manifest-cache none --skip-build --disable-swift-testing -j "$JOBS" ${FILTER[@]+"${FILTER[@]}"}

# SwiftPM's helper forwards locale arguments to the test process. Keep the
# fixed-English fixtures independent of the owner's system preferences.
DEVELOPER="${DEVELOPER_DIR:-$(xcode-select -p)}"
PLATFORM="$DEVELOPER/Platforms/MacOSX.platform/Developer"
HELPER="$DEVELOPER/Toolchains/XcodeDefault.xctoolchain/usr/libexec/swift/pm/swiftpm-testing-helper"
[[ -x "$HELPER" ]] || { echo "verify_mac: missing Swift Testing helper: $HELPER" >&2; exit 1; }
LOCALE=()
if (( ! SYSTEM_LOCALE )); then
  LOCALE=(-AppleLocale en_US -AppleLanguages '(en)')
fi
for target in LorvexCoreServiceTests LorvexAppleTests; do
  TEST="$BIN_DIR/$target.xctest/Contents/MacOS/$target"
  [[ -f "$TEST" ]] || { echo "verify_mac: missing test bundle: $target" >&2; exit 1; }
  DYLD_FRAMEWORK_PATH="$PLATFORM/Library/Frameworks:$PLATFORM/Library/PrivateFrameworks:$BIN_DIR${DYLD_FRAMEWORK_PATH:+:$DYLD_FRAMEWORK_PATH}" \
  DYLD_LIBRARY_PATH="$PLATFORM/usr/lib:$BIN_DIR${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" \
    run_tests "$HELPER" --test-bundle-path "$TEST" --experimental-maximum-parallelization-width "$JOBS" \
      ${FILTER[@]+"${FILTER[@]}"} "$TEST" --testing-library swift-testing ${LOCALE[@]+"${LOCALE[@]}"}
done
if (( HAS_FILTER && ! MATCHED )); then
  echo "verify_mac: no tests matched the filter in any Mac test component" >&2
  exit 69
fi
if (( RUN_CORE )); then
  (cd core && swift test -j "$JOBS")
fi
