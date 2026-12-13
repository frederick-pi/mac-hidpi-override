#!/usr/bin/env bats
load helper
# The script's own functions, for the tests that need no command.
source "$BATS_TEST_DIRNAME/../bin/hidpi"
set +u

# ------------------------------------------------------------ plist and bytes

@test "entries are Apple's 12 bytes" {
  local size hex
  while read -r size hex; do
    equal "$(entry_base64 "${size%x*}" "${size#*x}" | base64 --decode | od -An -v -tx1 | tr -d ' \n')" "$hex"
  done <<'SIZES'
1280x720 00000a00000005a000000001
1680x1050 00000d200000083400000001
1920x1200 00000f000000096000000001
SIZES
}

@test "the plist is valid, with the right keys, integer IDs and an escaped name" {
  local plist="$TEST_ROOT/out.plist" name='A&B <16"> Écran &amp;'
  render_plist 4a8b 0 "$name" "1280x720 1680x1050" >"$plist"
  plutil -lint "$plist"
  equal "$(grep -c '<key>' "$plist")" 4
  equal "$(grep -c '<integer>' "$plist")" 2
  equal "$(value "$plist" DisplayVendorID)" 19083
  equal "$(value "$plist" DisplayProductID)" 0
  equal "$(value "$plist" DisplayProductName)" "$name"
  equal "$(value "$plist" scale-resolutions)" 2
}

# ----------------------------------------------------------------- validation

@test "IDs: normalized, or rejected" {
  equal "$(normalize_id 0x4A8B) $(normalize_id 0610) $(normalize_id 0000)" "4a8b 610 0"
  local id
  for id in "" xyz 12345 0x -1 "4a 8b" ../4a '4a;id' $'4a\n0'; do fails normalize_id "$id"; done
}

@test "sizes: positive, whole, no larger than native, no repeats" {
  local size
  for size in 1600 0x0 1600x0 -1600x1000 1600x1000x1 1600X1000 100000x1 "1600x1000," ,1600x1000 "1600x1000 1280x800" 'a[0]x1'; do
    fails parse_sizes "$size" 2560x1600
    has "invalid size"
  done
  for size in 2561x1600 2560x1601 1600x1000,3840x2160; do
    fails parse_sizes "$size" 2560x1600
    has "larger than the panel"
  done
  "$HIDPI" enable --yes --sizes 2560x1600,1600x1000,1600x1000
  equal "$(value "$TARGET" scale-resolutions)" 2
}

@test "default sizes for 16:10 and 16:9 fit the panel" {
  equal "$(default_sizes 2560x1600 | xargs)" "2048x1280 1920x1200 1728x1080 1680x1050 1600x1000 1440x900 1280x800"
  equal "$(default_sizes 1680x1050 | xargs)" "1680x1050 1600x1000 1440x900 1280x800"
  equal "$(default_sizes 2560x1440 | xargs)" "2560x1440 2048x1152 1920x1080 1680x945 1600x900 1440x810 1280x720"
  equal "$(default_sizes 1920x1080 | xargs)" "1920x1080 1680x945 1600x900 1440x810 1280x720"
}

@test "enable refuses bad input and changes nothing" {
  local ids="--vendor 4a8b --product 0"
  refuses "invalid ID" "$HIDPI" enable --yes --vendor 12345 --product 0 --native 2560x1600
  # shellcheck disable=SC2086 # several options
  {
    refuses "invalid native" "$HIDPI" enable --yes $ids --native 2560x
    refuses "larger than" "$HIDPI" enable --yes $ids --native 2560x1600 --sizes 3840x2160
    refuses "pass --sizes" "$HIDPI" enable --yes $ids --native 3440x1440
    refuses "go together" "$HIDPI" enable --yes $ids
  }
  refuses "control characters" "$HIDPI" enable --yes --name $'two\nlines'
  refuses "missing value" "$HIDPI" enable --yes --sizes
  refuses "unknown option" "$HIDPI" enable --yes --frob x
  refuses "unknown command" "$HIDPI" frob
}

@test "vendor 610 needs --force" {
  refuses "is Apple" "$HIDPI" enable --yes --vendor 0x0610 --product a04e --native 2560x1600
  succeeds "$HIDPI" enable --dry-run --force --vendor 610 --product a04e --native 2560x1600
}

# ------------------------------------------------------------------ detection

@test "detect finds the monitor, skips the built-in panel" {
  succeeds "$HIDPI" detect
  equal "$output" "Monitor: vendor 4a8b, product 0, native 2560x1600 (now: 2560 x 1600 @ 144.00Hz)"
}

@test "native stays the panel's size while a scaled size is in use" {
  sed -i.bak 's/2560 x 1600/3200 x 2000/' "$TEST_ROOT/displays.json"
  succeeds "$HIDPI" detect
  has "native 2560x1600 (now: 3200 x 2000"
}

@test "enable stops when the display is missing, ambiguous or unreadable" {
  local json="$TEST_ROOT/displays.json"
  cp "$json" "$TEST_ROOT/original"
  sed 's/"4a8b"/"610"/' "$TEST_ROOT/original" >"$json"
  refuses "no external display" "$HIDPI" enable --yes
  sed 's/"610"/"10ac"/' "$TEST_ROOT/original" >"$json"
  refuses "more than one" "$HIDPI" enable --yes
  echo "not json" >"$json"
  refuses "could not read" "$HIDPI" enable --yes
  cp "$TEST_ROOT/original" "$json"
  : >"$TEST_ROOT/ioreg.plist"
  refuses "could not read the native" "$HIDPI" enable --yes
}

# --------------------------------------------------------------------- enable

@test "--dry-run shows path, plist and sizes, and writes nothing" {
  foreign
  local before
  before=$(snapshot)
  succeeds "$HIDPI" enable --dry-run --yes
  has "$TARGET"
  has "<key>scale-resolutions</key>"
  has "looks like 1680x1050  drawn at 3360x2100  00000D20 00000834 00000001"
  has "back up the existing override"
  equal "$(snapshot)" "$before"
}

@test "without a yes, nothing changes" {
  refuses "aborted" "$HIDPI" enable <<<"n"
  refuses "aborted" "$HIDPI" enable </dev/null
  "$HIDPI" enable <<<"y"
  refuses "aborted" "$HIDPI" disable </dev/null
}

@test "enable installs, records, says reboot, and uses sudo for nothing else" {
  succeeds "$HIDPI" enable --yes
  has "Reboot"
  equal "$(value "$TARGET" scale-resolutions)" 7
  equal "$(pref)" 1
  equal "$(cat "$STATE_DIR/manifest")" "previous	absent
override	4a8b	0	$(shasum -a 256 <"$TARGET" | cut -d ' ' -f 1)	-	$TARGET"
  equal "$(sed "s|$TMPDIR/[^ ]*|PLIST|" "$TEST_ROOT/sudo.log")" "install -d -m 755 -o root -g wheel ${TARGET%/*}
install -m 644 -o root -g wheel PLIST $TARGET
$DEFAULTS_CMD write /Library/Preferences/com.apple.windowserver DisplayResolutionEnabled -bool YES"
  equal "$(ls "$TMPDIR")" ""
}

@test "backups are never overwritten, and disable restores the original" {
  foreign
  cp "$TARGET" "$TEST_ROOT/original"
  # Within one second, so the timestamps collide.
  "$HIDPI" enable --yes
  "$HIDPI" enable --yes --sizes 1600x1000
  "$HIDPI" enable --yes --sizes 1440x900
  equal "$(find "$STATE_DIR/backups" -type f | wc -l | tr -d ' ')" 3
  equal "$(cat "$STATE_DIR"/backups/* | grep -c "Other tool")" 1
  "$HIDPI" disable --yes
  cmp "$TARGET" "$TEST_ROOT/original"
  equal "$(pref)" absent
}

@test "a failed step can be rerun or undone" {
  SUDO_FAILS_ON=install fails "$HIDPI" enable --yes
  [ ! -e "$STATE_DIR/manifest" ]
  SUDO_FAILS_ON=defaults fails "$HIDPI" enable --yes
  has "run enable again"
  "$HIDPI" enable --yes
  SUDO_FAILS_ON=defaults fails "$HIDPI" disable --yes
  [ -f "$TARGET" ]
  SUDO_FAILS_ON=rm fails "$HIDPI" disable --yes
  [ -f "$STATE_DIR/manifest" ]
  "$HIDPI" disable --yes
  [ ! -e "$TARGET" ]
  equal "$(pref)" absent
}

@test "never writes through a symbolic link" {
  mkdir -p "${TARGET%/*}"
  ln -s "$TEST_ROOT/displays.json" "$TARGET"
  refuses "symbolic link" "$HIDPI" enable --yes
}

# -------------------------------------------------------------------- disable

@test "disable removes only its own file" {
  refuses "nothing to disable" "$HIDPI" disable --yes
  foreign
  refuses "nothing to disable" "$HIDPI" disable --yes --vendor 4a8b --product 0
  rm "$TARGET"
  mkdir -p "${OTHER%/*}"
  echo other >"$OTHER"
  "$HIDPI" enable --yes
  succeeds "$HIDPI" disable --yes
  has "Reboot"
  [ ! -e "${TARGET%/*}" ]
  [ ! -e "$STATE_DIR/manifest" ]
  equal "$(cat "$OTHER")" other
}

@test "disable refuses a tampered file" {
  "$HIDPI" enable --yes
  echo "<!-- edited -->" >>"$TARGET"
  refuses "has changed since" "$HIDPI" disable --yes
  succeeds "$HIDPI" status
  has "MODIFIED"
}

@test "the setting goes back to what it was, unless changed since" {
  local before
  for before in 0 1; do
    echo "$before" >"$TEST_ROOT/pref"
    "$HIDPI" enable --yes
    equal "$(pref)" 1
    "$HIDPI" disable --yes
    equal "$(pref)" "$before"
  done
  "$HIDPI" enable --yes
  echo 0 >"$TEST_ROOT/pref"
  "$HIDPI" disable --yes
  equal "$(pref)" 0
}

@test "two overrides: disable needs IDs, and the setting goes with the last" {
  "$HIDPI" enable --yes
  "$HIDPI" enable --yes --vendor 10ac --product a0b1 --native 2560x1440
  refuses "more than one" "$HIDPI" disable --yes
  "$HIDPI" disable --yes --vendor 4a8b --product 0
  [ ! -e "$TARGET" ]
  [ -f "$OTHER" ]
  equal "$(pref)" 1
  "$HIDPI" disable --yes
  equal "$(pref)" absent
}

@test "status tells ours, missing and foreign apart" {
  "$HIDPI" enable --yes
  succeeds "$HIDPI" status
  has "$TARGET: matches the manifest"
  has "looks like 1680x1050"
  rm "$TARGET"
  succeeds "$HIDPI" status
  has "$TARGET: MISSING"
  rm "$STATE_DIR/manifest"
  foreign
  succeeds "$HIDPI" status
  has "$TARGET: not installed by this tool"
}

# --------------------------------------------------------------------- safety

@test "no network, background items or /System in the script; one URL, the DTD" {
  local banned='curl|wget|nc|ncat|netcat|telnet|s?ftp|ssh|scp|rsync|dig|nslookup|ping|openssl|python3?|perl|ruby|osascript|launchctl|csrutil|crontab|nohup'
  echo 'x=$(curl -s y)' | grep -qwE "$banned"
  fails grep -nwE "$banned" "$HIDPI"
  fails grep -niE '/dev/(tcp|udp)|LaunchAgent|LaunchDaemon|/System/' "$HIDPI"
  equal "$(grep -E '[a-z]+://' "$HIDPI")" \
    '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">'
}

@test "shellcheck passes" {
  command -v shellcheck >/dev/null || skip "shellcheck is not installed"
  shellcheck "$HIDPI"
}
