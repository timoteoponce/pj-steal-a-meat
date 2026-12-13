#!/usr/bin/env bash
# Steal a Meat - one script to set up, run, test and export the game.
set -euo pipefail

cd "$(dirname "$0")"
ROOT="$(pwd)"
GODOT_VERSION="4.7.2"
BUILD_DIR="$ROOT/build"

c_bold=$'\e[1m'; c_y=$'\e[33m'; c_g=$'\e[32m'; c_r=$'\e[31m'; c_0=$'\e[0m'
say()  { echo "${c_bold}${c_y}[steal-a-meat]${c_0} $*"; }
ok()   { echo "${c_bold}${c_g}[ok]${c_0} $*"; }
die()  { echo "${c_bold}${c_r}[error]${c_0} $*" >&2; exit 1; }

godot() {
  if command -v mise >/dev/null 2>&1; then
    mise exec -- godot "$@"
  elif command -v godot >/dev/null 2>&1; then
    command godot "$@"
  else
    die "Godot not found. Install mise (https://mise.jdx.dev) and run: ./build.sh setup"
  fi
}

cmd_setup() {
  say "Installing tools with mise (Godot $GODOT_VERSION)..."
  command -v mise >/dev/null 2>&1 || die "mise is required: https://mise.jdx.dev"
  mise trust -q "$ROOT/mise.toml" 2>/dev/null || true
  mise install
  cmd_import
  ok "Setup complete. Run: ./build.sh run"
}

cmd_import() {
  say "Importing project..."
  godot --headless --path "$ROOT" --import >/dev/null 2>&1 || godot --headless --path "$ROOT" --editor --quit >/dev/null 2>&1 || true
  ok "Imported"
}

cmd_run() {
  [ -d "$ROOT/.godot" ] || cmd_import
  say "Starting Steal a Meat... (F11 fullscreen, F3 fps)"
  godot --path "$ROOT" "$@"
}

cmd_editor() {
  godot --path "$ROOT" --editor "$@"
}

# Smoke test: loads every menu screen, drives the menus with a fake pad, then lets a bot play
# every stage (stealing, carrying home, cooking, collecting, shopping). Fails on any script error.
_run_check() {
  local name="$1"; shift
  local expect="$1"; shift
  local out
  out=$(timeout 600 godot --headless --path "$ROOT" --fixed-fps 60 "$@" 2>&1 || true)
  echo "== $name" >> "$CHECK_LOG"; echo "$out" >> "$CHECK_LOG"
  if echo "$out" | grep -q "SCRIPT ERROR\|^ERROR:"; then
    echo "$out" | grep -A4 "SCRIPT ERROR\|^ERROR:" | head -30
    die "$name: errors (full log: $CHECK_LOG)"
  fi
  if [ -n "$expect" ] && ! echo "$out" | grep -q "$expect"; then
    die "$name: did not complete (full log: $CHECK_LOG)"
  fi
  local summary; summary=$(echo "$out" | grep -o "STAGE OK.*" || true)
  ok "$name ${summary}"
}

cmd_check() {
  cmd_import
  mkdir -p "$BUILD_DIR"
  CHECK_LOG="$BUILD_DIR/check.log"
  : > "$CHECK_LOG"
  for sc in title kids stages settings controls players; do
    _run_check "screen: $sc" "" --quit-after 30 -- --screen "$sc"
  done
  _run_check "gamepad menu navigation" "PAD TEST OK" -- --pad-test
  _run_check "bot plays House of Sara (Ulises)" "STAGE OK.*deposits=[1-9]" -- --demo sara --kid ulises --seconds 120
  _run_check "bot plays House of Lucy (Charlie)" "STAGE OK" -- --demo lucy --kid charlie --seconds 90 --coins 2000
  _run_check "bot plays Cage of Koga (Silvan)" "STAGE OK" -- --demo koga --kid silvan --seconds 90 --coins 8000
  _run_check "2-player co-op bots in House of Lucy (split-screen)" "STAGE OK.*players=2" -- --demo lucy --players 2 --kid ulises --kid2 silvan --seconds 60 --coins 2000
  _run_check "hands-off player in Sara (rivals + animals only)" "STAGE OK" -- --play sara --seconds 60
  ok "All checks passed"
}

cmd_export() {
  [ -d "$ROOT/.godot" ] || cmd_import
  local tdir="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
  if [ ! -f "$tdir/linux_release.x86_64" ]; then
    say "Downloading Godot $GODOT_VERSION export templates (~1 GB, one time)..."
    local tmp; tmp="$(mktemp -d)"
    curl -L --fail -o "$tmp/templates.tpz" \
      "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
    mkdir -p "$tdir"
    unzip -q -o "$tmp/templates.tpz" -d "$tmp"
    cp -r "$tmp/templates/." "$tdir/"
    rm -rf "$tmp"
  fi
  mkdir -p "$BUILD_DIR"
  say "Exporting Linux build..."
  godot --headless --path "$ROOT" --export-release "Linux" "$BUILD_DIR/steal-a-meat.x86_64"
  ok "Built $BUILD_DIR/steal-a-meat.x86_64"
}

# Installs the exported game for the current user only (no sudo): binary, launcher on PATH,
# app-menu entry and icon, all under ~/.local.
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/steal-a-meat"
BIN_LINK="$HOME/.local/bin/steal-a-meat"
DESKTOP_FILE="${XDG_DATA_HOME:-$HOME/.local/share}/applications/steal-a-meat.desktop"
ICON_FILE="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/apps/steal-a-meat.svg"

cmd_install() {
  cmd_export
  say "Installing for $USER into ~/.local ..."
  mkdir -p "$APP_DIR" "$(dirname "$BIN_LINK")" "$(dirname "$DESKTOP_FILE")" "$(dirname "$ICON_FILE")"
  install -m 755 "$BUILD_DIR/steal-a-meat.x86_64" "$APP_DIR/steal-a-meat.x86_64"
  install -m 644 "$ROOT/icon.svg" "$ICON_FILE"
  ln -sf "$APP_DIR/steal-a-meat.x86_64" "$BIN_LINK"
  cat > "$DESKTOP_FILE" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Steal a Meat
GenericName=Sneak and Steal Game
Comment=Sneak past cats and wolves, steal the meat, run home
Exec=$APP_DIR/steal-a-meat.x86_64
Icon=steal-a-meat
Terminal=false
Categories=Game;ArcadeGame;
Keywords=steal;cats;wolves;bricks;
DESKTOP
  command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "$(dirname "$DESKTOP_FILE")" || true
  command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -t "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor" 2>/dev/null || true
  ok "Installed! Start it from your app menu (Steal a Meat) or run: steal-a-meat"
  case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) say "Note: ~/.local/bin is not on your PATH; use the app menu or $APP_DIR/steal-a-meat.x86_64" ;; esac
}

cmd_uninstall() {
  rm -f "$BIN_LINK" "$DESKTOP_FILE" "$ICON_FILE" "$APP_DIR/steal-a-meat.x86_64"
  rmdir "$APP_DIR" 2>/dev/null || true
  ok "Uninstalled (your save is kept)"
}

cmd_pads() {
  say "Connected game controllers:"
  godot --headless --path "$ROOT" --script res://tools/list_pads.gd 2>/dev/null | grep -v "^Godot Engine" || true
}

cmd_reset_save() {
  local f="$HOME/.local/share/godot/app_userdata/Steal a Meat/steal_a_meat_save.json"
  if [ -f "$f" ]; then
    mv "$f" "$f.bak"
    ok "Save moved to $f.bak"
  else
    say "No save file found"
  fi
}

cmd_clean() {
  rm -rf "$ROOT/.godot" "$BUILD_DIR"
  ok "Cleaned"
}

usage() {
  cat <<EOF
${c_bold}Steal a Meat build script${c_0}

  ./build.sh setup        Install Godot via mise and import the project
  ./build.sh run          Play the game (extra args go to Godot, e.g. -- --play sara)
  ./build.sh editor       Open the Godot editor
  ./build.sh check [ids]  Smoke test: all screens, pad navigation, a bot plays every stage
  ./build.sh export       Build a standalone Linux executable into build/
  ./build.sh install      Export and install for this user (~/.local: app menu + 'steal-a-meat' command)
  ./build.sh uninstall    Remove the user install (keeps your save)
  ./build.sh pads         List detected game controllers
  ./build.sh reset-save   Back up and reset your save (money, pen, upgrades)
  ./build.sh clean        Remove caches and build output
EOF
}

case "${1:-run}" in
  setup) cmd_setup ;;
  run) shift || true; cmd_run "$@" ;;
  editor) shift; cmd_editor "$@" ;;
  check) shift; cmd_check "$@" ;;
  export) cmd_export ;;
  install) cmd_install ;;
  uninstall) cmd_uninstall ;;
  pads) cmd_pads ;;
  reset-save) cmd_reset_save ;;
  clean) cmd_clean ;;
  import) cmd_import ;;
  -h|--help|help) usage ;;
  *) usage; exit 1 ;;
esac
