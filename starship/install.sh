#!/usr/bin/env bash
#
# Reproduces the Starship prompt setup from this machine on another one:
#   - Starship installed via the official curl installer (never the distro
#     package, which caused problems before)
#   - FiraCode Nerd Font installed under ~/.fonts
#   - `eval "$(starship init bash)"` wired into ~/.bashrc
#   - ~/.config/starship.toml deployed (icons + the "claude-code" profile)
#   - GNOME Terminal (default profile) font selection, and Konsole/Yakuake
#     font selection — whichever of the two is actually installed
#   - Claude Code statusline wired to `starship statusline claude-code`
#     (only if Claude Code is installed)
#
# Idempotent and safe to re-run: the conditional blocks (GNOME Terminal,
# Yakuake, Claude Code) are skipped with a message if the target tool isn't
# installed yet, and complete themselves the next time you run this script
# after installing that tool. Run this from inside your normal graphical
# session (not over a plain SSH shell) so gsettings/dbus is available for
# the GNOME Terminal step. Never calls sudo itself (the official Starship
# installer does that on its own if it needs to write to /usr/local/bin).

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
NERD_FONT_VERSION="${NERD_FONT_VERSION:-3.4.0}"

GNOME_TERM_RESULT="not attempted"
YAKUAKE_RESULT="not attempted"
CLAUDE_RESULT="not attempted"

log() { printf '\n==> %s\n' "$1"; }
note() { printf '    %s\n' "$1"; }
backup_if_exists() {
  [ -f "$1" ] && cp "$1" "$1.bak.$(date +%Y%m%d%H%M%S)"
  return 0
}

# 1. Dependency check -------------------------------------------------------
log "Checking dependencies"
missing=()
for cmd in curl unzip fc-cache jq; do
  command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
done
if [ "${#missing[@]}" -gt 0 ]; then
  note "Missing: ${missing[*]}"
  note "Install them first, e.g.:"
  note "  sudo apt install ${missing[*]/fc-cache/fontconfig}"
  exit 1
fi
note "OK: curl, unzip, fc-cache, jq all present"

# 2. Distro package conflict -------------------------------------------------
log "Checking for a conflicting distro 'starship' package"
if dpkg -s starship >/dev/null 2>&1; then
  note "WARNING: a distro package 'starship' is installed alongside the"
  note "curl-installed binary. This is the exact setup that caused trouble"
  note "before. Consider removing it manually:"
  note "  sudo apt remove starship"
else
  note "OK: no distro 'starship' package installed"
fi

# 3. Starship binary ---------------------------------------------------------
log "Checking Starship binary"
if command -v starship >/dev/null 2>&1; then
  note "Already installed: $(command -v starship) ($(starship --version | head -n1))"
else
  note "Not found, running the official installer"
  curl -sS https://starship.rs/install.sh | sh -s -- --yes
fi

# 4. ~/.bashrc init line ------------------------------------------------------
log "Wiring Starship into ~/.bashrc"
if grep -qF 'eval "$(starship init bash)"' "$HOME/.bashrc" 2>/dev/null; then
  note "Already present, nothing to do"
else
  {
    printf '\n###########################################\n'
    printf '# enable starship\n'
    printf 'eval "$(starship init bash)"\n'
  } >>"$HOME/.bashrc"
  note "Added to ~/.bashrc"
fi

# 5. Nerd Font -----------------------------------------------------------------
log "Checking Nerd Font (FiraCode)"
if fc-list | grep -qi "FiraCode Nerd Font"; then
  note "Already installed"
else
  note "Downloading FiraCode Nerd Font v${NERD_FONT_VERSION}"
  mkdir -p "$HOME/.fonts"
  tmp_zip="$(mktemp --suffix=.zip)"
  trap 'rm -f "$tmp_zip"' EXIT
  curl -fsSL -o "$tmp_zip" \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/v${NERD_FONT_VERSION}/FiraCode.zip"
  unzip -oq "$tmp_zip" -d "$HOME/.fonts"
  fc-cache -f "$HOME/.fonts" >/dev/null
  rm -f "$tmp_zip"
  trap - EXIT
  note "Installed to ~/.fonts and refreshed font cache"
fi

# 6. starship.toml -------------------------------------------------------------
log "Deploying starship.toml"
mkdir -p "$HOME/.config"
target_toml="$HOME/.config/starship.toml"
if [ -f "$target_toml" ] && ! cmp -s "$SCRIPT_DIR/starship.toml" "$target_toml"; then
  backup_if_exists "$target_toml"
  note "Existing config differs, backed up before overwriting"
fi
cp "$SCRIPT_DIR/starship.toml" "$target_toml"
note "Deployed to $target_toml"

# 7a. GNOME Terminal (default) font selection (conditional) --------------------
log "GNOME Terminal (default) font selection"
if command -v gsettings >/dev/null 2>&1 &&
  gsettings list-schemas 2>/dev/null | grep -q '^org.gnome.Terminal.ProfilesList$'; then
  default_uuid="$(gsettings get org.gnome.Terminal.ProfilesList default 2>/dev/null | tr -d "'" || true)"
  if [ -n "$default_uuid" ]; then
    profile_schema="org.gnome.Terminal.Legacy.Profile:/org/gnome/terminal/legacy/profiles:/:$default_uuid/"
    current_font="$(gsettings get "$profile_schema" font 2>/dev/null || true)"
    if printf '%s' "$current_font" | grep -qi 'nerd font'; then
      note "Default profile already uses a Nerd Font"
      GNOME_TERM_RESULT="done (already configured)"
    else
      gsettings set "$profile_schema" use-system-font false
      gsettings set "$profile_schema" font 'FiraCode Nerd Font Mono 11'
      note "Set default profile font to FiraCode Nerd Font Mono"
      GNOME_TERM_RESULT="done"
    fi
  else
    note "Could not determine the default profile UUID, skipping"
    GNOME_TERM_RESULT="skipped (no default profile found)"
  fi
else
  note "GNOME Terminal not detected (or gsettings/dbus unavailable), skipping."
  note "Re-run this script (from inside your graphical session) after installing"
  note "GNOME Terminal to complete this step."
  GNOME_TERM_RESULT="skipped (GNOME Terminal not installed or no dbus session)"
fi

# 7b. Konsole/Yakuake font selection (conditional) -------------------------------
log "Konsole/Yakuake font selection"
if command -v yakuake >/dev/null 2>&1 || command -v konsole >/dev/null 2>&1; then
  profile_dir="$HOME/.local/share/konsole"
  profile_name="starship-nerdfont.profile"
  profile_file="$profile_dir/$profile_name"
  mkdir -p "$profile_dir"

  if [ ! -f "$profile_file" ] || ! grep -q '^Font=' "$profile_file"; then
    backup_if_exists "$profile_file"
    cat >"$profile_file" <<'EOF'
[Appearance]
Font=FiraCode Nerd Font Mono,11,-1,5,50,0,0,0,0,0

[General]
Name=Starship Nerd Font
Parent=FALLBACK/

[Scrolling]
HistorySize=2000
EOF
    note "Created dedicated profile: $profile_file"
  else
    note "Dedicated profile already has a Font= entry, leaving it as-is"
  fi

  konsolerc="$HOME/.config/konsolerc"
  existing_default=""
  if [ -f "$konsolerc" ]; then
    existing_default="$(grep '^DefaultProfile=' "$konsolerc" 2>/dev/null | tail -n1 | cut -d= -f2- || true)"
  fi

  if [ "$existing_default" = "$profile_name" ]; then
    note "konsolerc already defaults to our profile"
    YAKUAKE_RESULT="done (already configured)"
  elif [ -n "$existing_default" ]; then
    note "konsolerc already has a different DefaultProfile ('$existing_default')."
    note "Not overriding your existing choice. To use the Nerd Font profile"
    note "manually: right-click Yakuake > Edit Current Profile > Appearance,"
    note "or set DefaultProfile=$profile_name in $konsolerc yourself."
    YAKUAKE_RESULT="skipped (existing DefaultProfile left untouched)"
  else
    backup_if_exists "$konsolerc"
    if [ -f "$konsolerc" ] && grep -q '^\[Desktop Entry\]' "$konsolerc"; then
      sed -i "/^\[Desktop Entry\]/a DefaultProfile=$profile_name" "$konsolerc"
    else
      {
        [ -f "$konsolerc" ] && cat "$konsolerc"
        printf '\n[Desktop Entry]\nDefaultProfile=%s\n' "$profile_name"
      } >"$konsolerc.tmp"
      mv "$konsolerc.tmp" "$konsolerc"
    fi
    note "Set DefaultProfile=$profile_name in $konsolerc"
    note "Restart Konsole/Yakuake for it to take effect."
    YAKUAKE_RESULT="done"
  fi
else
  note "Yakuake/Konsole not installed, skipping."
  note "Re-run this script after installing Yakuake to complete this step."
  YAKUAKE_RESULT="skipped (Yakuake/Konsole not installed)"
fi

# 8 & 9. Claude Code statusline integration (conditional) ----------------------
log "Claude Code statusline integration"
if [ -d "$HOME/.claude" ] || command -v claude >/dev/null 2>&1; then
  mkdir -p "$HOME/.claude"
  cp "$SCRIPT_DIR/statusline-last-skill.sh" "$HOME/.claude/statusline-last-skill.sh"
  chmod +x "$HOME/.claude/statusline-last-skill.sh"
  note "Deployed statusline-last-skill.sh"

  settings="$HOME/.claude/settings.json"
  if [ -f "$settings" ]; then
    backup_if_exists "$settings"
    tmp="$(mktemp)"
    jq '.statusLine = {"type": "command", "command": "starship statusline claude-code"}' \
      "$settings" >"$tmp"
    mv "$tmp" "$settings"
  else
    jq -n '{"statusLine": {"type": "command", "command": "starship statusline claude-code"}}' \
      >"$settings"
  fi
  note "statusLine wired in $settings (only that key was touched)"
  CLAUDE_RESULT="done"
else
  note "Claude Code not installed (~/.claude not found), skipping."
  note "Re-run this script after installing Claude Code to complete this step."
  CLAUDE_RESULT="skipped (Claude Code not installed)"
fi

# 10. Summary --------------------------------------------------------------------
log "Summary"
note "Starship binary + bash prompt + Nerd Font + starship.toml: done"
note "GNOME Terminal font selection: $GNOME_TERM_RESULT"
note "Konsole/Yakuake font selection: $YAKUAKE_RESULT"
note "Claude Code statusline: $CLAUDE_RESULT"
note "See README.md for manual checks (font not showing, other terminals, etc.)"
