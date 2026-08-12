# gnome-terminal-clipboard-fix

Two GNOME Terminal clipboard annoyances, diagnosed and fixed:

1. A TUI says **"copied to clipboard"** but pasting gives you nothing.
2. Pasting requires **`Ctrl+Shift+V`** and you want plain **`Ctrl+V`**.

```bash
git clone https://github.com/codebyshoaib/gnome-terminal-clipboard-fix
cd gnome-terminal-clipboard-fix
./setup.sh test     # does your terminal honour clipboard writes from apps?
./setup.sh apply    # rebind paste to Ctrl+V
```

No dependencies beyond what Ubuntu/GNOME already ships. `apply` takes effect
immediately — no restart, no logout.

---

## 1. "copied to clipboard" but nothing pastes

**Cause: the terminal silently threw the copy away, and the app can't tell.**

A TUI (Claude Code, some editors, tmux) enables mouse reporting, so your drag
never reaches the terminal's own selection logic — the *application* receives the
mouse events. To copy, the app sends **OSC 52**, an escape sequence asking the
terminal to set the system clipboard.

OSC 52 has **no acknowledgement**. The app prints "copied to clipboard" the moment
it writes the sequence, not when the clipboard actually changes. A terminal without
OSC 52 support drops it on the floor and nobody finds out.

GNOME Terminal 3.52 on **VTE 0.76** (Ubuntu 24.04) does not support it:

```console
$ gnome-terminal --version
# GNOME Terminal 3.52.0 using VTE 0.76.0 +BIDI +GNUTLS +ICU +SYSTEMD

$ strings /usr/lib/x86_64-linux-gnu/libvte-2.91.so.0 | grep -icE 'osc.*52'
0
```

Don't trust a version number for this — probe it:

```bash
./setup.sh test
```

It base64-encodes a sentinel, sends it via OSC 52, reads the clipboard back, and
restores your previous contents if the write worked.

### Workaround: hold Shift

**`Shift` + drag.** Shift takes the mouse back from the application, so the
terminal makes the selection itself. Then `Ctrl+Shift+C`, or middle-click to paste
the PRIMARY selection.

This applies to every mouse-reporting program — `vim`, `htop`, `less`, `tmux`, not
just the one you noticed it in.

### Two gotchas when copying out of a TUI

- **Box-drawing characters tag along.** Dragging across a framed panel pulls `─`
  (U+2500) into the buffer. Select *inside* a code block, not across its borders.
- **Non-breaking spaces.** Some prompts pad with U+00A0, which looks exactly like a
  space and breaks the command when you paste it into a shell. Strip the prompt
  marker and the character after it.

### Real fix

Use a terminal that implements OSC 52: **Ghostty, kitty, WezTerm, foot**. Upgrading
VTE alone means leaving your distro's packages, which is rarely worth it.

Through `tmux` or `screen`, OSC 52 additionally needs passthrough — for tmux,
`set -g set-clipboard on`.

---

## 2. Paste with `Ctrl+V` instead of `Ctrl+Shift+V`

```bash
./setup.sh apply     # Ctrl+V
./setup.sh revert    # back to Ctrl+Shift+V
```

Or by hand:

```bash
gsettings set org.gnome.Terminal.Legacy.Keybindings:/org/gnome/terminal/legacy/keybindings/ \
  paste '<Control>v'
```

### What this costs you

The terminal now consumes `Ctrl+V` before the application ever sees it:

- **`Ctrl+V` in readline and vim** (`quoted-insert` / literal-next — how you type a
  raw control character, e.g. `Ctrl+V` then `Tab` for a literal tab) stops working.
- **Clipboard image paste in TUIs** that bind `Ctrl+V` for it, such as Claude Code.
  Drag the file into the terminal or type its path instead.

### Why `copy` is left alone

`Ctrl+C` must stay **SIGINT** — rebind it to copy and you lose the ability to
interrupt a running command. This repo does not touch the `copy` binding.

---

## X11: your clipboard dies with the window

On X11 the application that copied *owns* the CLIPBOARD selection and serves the
data on request. Close that terminal window and your clipboard is empty — nothing
cached it. If that bites you, run a clipboard manager:

```bash
sudo apt install gpaste-2      # or the Clipboard Indicator GNOME extension
```

Separate problem from the two above, same symptom bucket ("paste gives me nothing"),
so it's worth ruling out.

## Scope

GNOME Terminal specifically — the keybinding lives in a GNOME Terminal GSettings
schema. The OSC 52 probe works in any terminal. Not tested on Ptyxis or GNOME
Console, which use different schemas.

## License

MIT
