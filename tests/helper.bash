# shellcheck shell=bash disable=SC2154 # bats sets status and output
# Every path and command that could reach the real system points into a
# throwaway folder or at a stub.

setup() {
  HIDPI="$BATS_TEST_DIRNAME/../bin/hidpi"
  TEST_ROOT="$(cd "$(mktemp -d)" && pwd -P)"
  mkdir "$TEST_ROOT/tmp"
  export TEST_ROOT HOME="$TEST_ROOT" TMPDIR="$TEST_ROOT/tmp"
  export OVERRIDES_BASE="$TEST_ROOT/overrides" STATE_DIR="$TEST_ROOT/state"
  local stubs="$BATS_TEST_DIRNAME/stubs"
  export SUDO="$stubs/sudo" DEFAULTS_CMD="$stubs/defaults"
  export SYSTEM_PROFILER_CMD="$stubs/system_profiler" IOREG_CMD="$stubs/ioreg"
  if ! command -v plutil >/dev/null; then PATH="$PATH:$BATS_TEST_DIRNAME/linux"; fi

  cp "$BATS_TEST_DIRNAME/fixtures/uperfect-and-builtin.json" "$TEST_ROOT/displays.json"
  cp "$BATS_TEST_DIRNAME/fixtures/ioreg.plist" "$TEST_ROOT/ioreg.plist"
  TARGET="$OVERRIDES_BASE/DisplayVendorID-4a8b/DisplayProductID-0"
  OTHER="$OVERRIDES_BASE/DisplayVendorID-10ac/DisplayProductID-a0b1"
}

teardown() { rm -rf "$TEST_ROOT"; }

# Functions, not [[ ]]: bash 3.2 ignores a failing [[ ]] in the middle of a test.
equal() { [ "$1" = "$2" ] || { printf 'expected: %s\nactual:   %s\n' "$2" "$1"; return 1; }; }
has() { case "$output" in *"$1"*) ;; *) printf 'missing: %s\nin: %s\n' "$1" "$output"; return 1 ;; esac; }
lacks() { case "$output" in *"$1"*) printf 'unexpected: %s\nin: %s\n' "$1" "$output"; return 1 ;; esac; }
succeeds() { run "$@"; [ "$status" -eq 0 ] || { echo "$output"; return 1; }; }
fails() { run "$@"; [ "$status" -eq 1 ] || { echo "status $status: $output"; return 1; }; }

# Fails with message $1 and leaves every file as it was.
refuses() {
  local message="$1" before
  shift
  before=$(snapshot)
  fails "$@"
  has "$message"
  equal "$(snapshot)" "$before"
}

snapshot() { (cd "$TEST_ROOT" && find . | sort && find . -type f -exec cksum {} + | sort); }
pref() { cat "$TEST_ROOT/pref" 2>/dev/null || echo absent; }
value() { plutil -extract "$2" raw -o - "$1"; }
foreign() { mkdir -p "${TARGET%/*}" && render_plist 4a8b 0 "Other tool" 1024x640 >"$TARGET"; }
