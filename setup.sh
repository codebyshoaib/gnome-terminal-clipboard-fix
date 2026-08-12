#!/usr/bin/env bash
# Fix GNOME Terminal clipboard annoyances. See README.md.
set -euo pipefail

SCHEMA="org.gnome.Terminal.Legacy.Keybindings:/org/gnome/terminal/legacy/keybindings/"
DEFAULT_PASTE='<Control><Shift>v'
WANT_PASTE='<Control>v'

die() { printf 'error: %s\n' "$1" >&2; exit 1; }

# Read CLIPBOARD via whatever is installed. Ubuntu ships none of xclip/xsel/wl-paste
# by default, so python3-gi (which GNOME itself depends on) is the fallback.
read_clipboard() {
  if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-paste >/dev/null 2>&1; then
    wl-paste -n 2>/dev/null || true
  elif command -v xclip >/dev/null 2>&1; then
    xclip -o -selection clipboard 2>/dev/null || true
  elif command -v xsel >/dev/null 2>&1; then
    xsel -bo 2>/dev/null || true
  else
    python3 - <<'PY' 2>/dev/null || true
import gi
gi.require_version('Gtk', '3.0')
from gi.repository import Gtk, Gdk
d = Gdk.Display.get_default()
t = Gtk.Clipboard.get_for_display(d, Gdk.SELECTION_CLIPBOARD).wait_for_text()
print(t if t else '', end='')
PY
  fi
}

set_paste() {
  local want="$1"
  command -v gsettings >/dev/null 2>&1 || die "gsettings not found (install libglib2.0-bin)"
  gsettings set "$SCHEMA" paste "$want"
  # read back: gsettings silently accepts junk accelerators
  local got
  got=$(gsettings get "$SCHEMA" paste)
  [ "$got" = "'$want'" ] || die "wrote $want but terminal reports $got"
  printf 'paste keybinding is now %s (applies live, no restart)\n' "$got"
}

# Ask the terminal to set the clipboard via OSC 52 and check whether it obeyed.
# This is a capability probe, not a version guess -- works in any terminal.
test_osc52() {
  [ -t 1 ] || die "--test needs a real terminal, not a pipe"
  local sentinel before after
  sentinel="osc52-probe-$$"
  before=$(read_clipboard)

  printf '\033]52;c;%s\a' "$(printf '%s' "$sentinel" | base64 | tr -d '\n')" > /dev/tty
  sleep 0.4
  after=$(read_clipboard)

  if [ "$after" = "$sentinel" ]; then
    # It works, so we can restore the old contents the same way.
    [ -n "$before" ] && printf '\033]52;c;%s\a' \
      "$(printf '%s' "$before" | base64 | tr -d '\n')" > /dev/tty
    cat <<'EOF'
OSC 52: SUPPORTED
  Apps in this terminal can set your clipboard themselves, so a TUI saying
  "copied to clipboard" is telling the truth.
EOF
  else
    cat <<'EOF'
OSC 52: NOT SUPPORTED (clipboard unchanged)
  This terminal silently discards clipboard writes from applications. OSC 52 has
  no acknowledgement, so a TUI cannot detect the failure -- it prints
  "copied to clipboard" and nothing lands.

  Workaround: hold Shift while dragging. Shift takes the mouse back from the
  application so the terminal makes the selection itself, then Ctrl+Shift+C
  (or middle-click to paste the PRIMARY selection).

  Real fix: use a terminal that implements OSC 52 -- Ghostty, kitty, WezTerm, foot.
EOF
  fi
}

status() {
  printf 'terminal : %s\n' "$(gnome-terminal --version 2>/dev/null | sed 's/^# //' || echo unknown)"
  printf 'paste    : %s\n' "$(gsettings get "$SCHEMA" paste 2>/dev/null || echo unknown)"
  printf 'copy     : %s\n' "$(gsettings get "$SCHEMA" copy 2>/dev/null || echo unknown)"
  printf 'session  : %s\n' "${XDG_SESSION_TYPE:-unknown}"
}

case "${1:-apply}" in
  apply)  set_paste "$WANT_PASTE" ;;
  revert) set_paste "$DEFAULT_PASTE" ;;
  test)   test_osc52 ;;
  status) status ;;
  -h|--help|help)
    cat <<'EOF'
usage: ./setup.sh [apply|revert|test|status]

  apply    rebind paste to Ctrl+V          (default)
  revert   restore the Ctrl+Shift+V default
  test     probe whether this terminal honours OSC 52 clipboard writes
  status   show current terminal + keybindings
EOF
    ;;
  *) die "unknown command '${1}'; try --help" ;;
esac
