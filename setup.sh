#!/bin/bash

set -euo pipefail

# Session-env recovery (see install.sh): the installer can run without the
# interactive shell's environment, and caelestia-on needs IPC + hyprctl.
: "${OMARCHY_PATH:=/usr/share/omarchy}"
export OMARCHY_PATH
if [[ -z ${WAYLAND_DISPLAY:-} ]]; then
  _wl=$(ls -t "${XDG_RUNTIME_DIR:-/run/user/$UID}"/wayland-[0-9]* 2>/dev/null | grep -v '\.lock$' | head -n1)
  [[ -n ${_wl:-} ]] && export WAYLAND_DISPLAY=${_wl##*/}
fi
if [[ -z ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
  _hs=$(ls -t "${XDG_RUNTIME_DIR:-/run/user/$UID}"/hypr/ 2>/dev/null | head -n1)
  [[ -n ${_hs:-} ]] && export HYPRLAND_INSTANCE_SIGNATURE=$_hs
fi
unset _wl _hs

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="$HOME/.local/share/caelestia-shell"
QSDIR="$PREFIX/qs"
STATE="$HOME/.local/state/caelestia-mode"
DOTFILES_REPO="${DOTFILES_REPO:-https://gitlab.eshayat.com/eshayat/dotfiles.git}"
DOTFILES_BRANCH="${DOTFILES_BRANCH:-main}"
DOTFILES_DIR="$PREFIX/dotfiles-src"

install_payload() {
  local src="$1" dst="$2" mode="${3:-644}"
  install -Dm"$mode" "$src" "$dst"
}

[[ -d $QSDIR ]] || {
  printf 'Caelestia is not built yet. Run ./install.sh first.\n' >&2
  exit 1
}

mkdir -p "$STATE" "$HOME/.local/bin" "$HOME/.local/share/icons/Caelestia-MacOS" "$HOME/.config/caelestia" "$HOME/.config/omarchy/bridges/caelestia" "$HOME/.config/omarchy/plugins/thepiratefox.nullbar" "$HOME/.config/systemd/user"

# The dotfiles installer replaces bindings.lua. Capture the user's live edits
# before running it, and restore the same mode's bindings afterwards.
# If setup stops before that, put them back: the next run would otherwise
# capture the dotfiles version over the only copy of the user's edits.
if [[ -f $HOME/.config/hypr/bindings.lua ]]; then
  current_mode="$(cat "$STATE/mode" 2>/dev/null || true)"
  if [[ $current_mode == caelestia ]] ||
     { [[ $current_mode != omarchy ]] && grep -q '^-- Caelestia-only overrides\.' "$HOME/.config/hypr/bindings.lua"; }; then
    captured_bindings="$STATE/bindings.caelestia.lua"
  else
    captured_bindings="$STATE/bindings.omarchy.lua"
  fi
  cp -a "$HOME/.config/hypr/bindings.lua" "$captured_bindings"
  trap 'cp -a "$captured_bindings" "$HOME/.config/hypr/bindings.lua"' EXIT
fi

go -C "$ROOT" build -o "$HOME/.local/bin/caelestia-confetti" ./cmd/caelestia-confetti

for file in "$ROOT"/payload/bin/*; do
  [[ -f $file ]] || continue
  install_payload "$file" "$HOME/.local/bin/$(basename "$file")" 755
done

for file in "$ROOT"/payload/bridges/caelestia/* "$ROOT"/bridges/caelestia/*; do
  install_payload "$file" "$HOME/.config/omarchy/bridges/caelestia/$(basename "$file")" 755
done

while IFS= read -r -d '' file; do
  rel="${file#"$ROOT/payload/qs/"}"
  install_payload "$file" "$QSDIR/$rel"
done < <(find "$ROOT/payload/qs" -type f -print0)

# Retired payload overrides: files the payload used to ship under these paths
# but no longer does (renamed upstream or folded back). cmake --install and the
# loop above only add/overwrite, so without this a stale copy lingers in the
# prefix and can shadow the replacement (e.g. the old AppItem.qml vs items/).
for retired in \
  "modules/launcher/AppItem.qml" \
  "modules/confetti/Wrapper.qml" \
  "services/Confetti.qml" \
; do
  rm -f "$QSDIR/$retired"
done

if [[ -d $DOTFILES_DIR/.git ]]; then
  git -C "$DOTFILES_DIR" pull --ff-only origin "$DOTFILES_BRANCH"
else
  git clone --depth=1 --branch "$DOTFILES_BRANCH" "$DOTFILES_REPO" "$DOTFILES_DIR"
fi

# The dotfiles installer applies a theme after copying every config. Omarchy's
# theme command can block while this setup is replacing its shell, and the same
# theme is already active. Skip only that activation; all config categories and
# theme files are still installed.
real_omarchy="$(type -P omarchy)"
omarchy() {
  if [[ ${1:-} == "theme" && ${2:-} == "set" ]]; then
    return 0
  fi
  "$real_omarchy" "$@"
}
export real_omarchy
export -f omarchy
bash "$DOTFILES_DIR/install.sh" --all
unset -f omarchy
unset real_omarchy

merge_json_preserving_user() {
  local src="$1" dst="$2"
  if [[ -f $dst ]]; then
    local tmp
    tmp="$(mktemp)"
    sed "s#/home/esh#$HOME#g" "$src" > "$tmp.src"
    python3 - "$tmp.src" "$dst" <<'PY' > "$tmp.merged"
import json, sys
with open(sys.argv[1]) as f:
    base = json.load(f)
try:
    with open(sys.argv[2]) as f:
        user = json.load(f)
except (OSError, ValueError):
    user = {}
def merge(b, u):
    if isinstance(b, dict) and isinstance(u, dict):
        out = dict(b)
        for k, v in u.items():
            out[k] = merge(b[k], v) if k in b else v
        return out
    return u
json.dump(merge(base, user), open(sys.argv[1] + ".tmp", "w"), indent=4)
with open(sys.argv[1] + ".tmp") as f:
    sys.stdout.write(f.read())
PY
    mv "$tmp.merged" "$dst"
    rm -f "$tmp.src" "$tmp.src.tmp" "$tmp.merged" "$tmp"
  else
    sed "s#/home/esh#$HOME#g" "$src" > "$dst"
  fi
}

merge_json_preserving_user "$ROOT/payload/config/caelestia/shell.json" "$HOME/.config/caelestia/shell.json"
merge_json_preserving_user "$ROOT/payload/config/caelestia/shell-tokens.json" "$HOME/.config/caelestia/shell-tokens.json"

# Older installs preserved a command removed by Omarchy. Only replace that
# exact legacy value so users' custom logout commands remain untouched.
if jq -e '.session.commands.logout == ["omarchy-system-logout"]' "$HOME/.config/caelestia/shell.json" >/dev/null; then
  config_tmp="$(mktemp)"
  jq '.session.commands.logout = ["omarchy", "system", "logout"]' \
    "$HOME/.config/caelestia/shell.json" > "$config_tmp"
  mv "$config_tmp" "$HOME/.config/caelestia/shell.json"
fi

config_tmp="$(mktemp)"
jq 'if .sizes.dashboard.userWidth == 213 then .sizes.dashboard.userWidth = 232 else . end
    | if .sizes.dashboard.dateTimeWidth == 69 then .sizes.dashboard.dateTimeWidth = 78 else . end' \
  "$HOME/.config/caelestia/shell-tokens.json" > "$config_tmp"
mv "$config_tmp" "$HOME/.config/caelestia/shell-tokens.json"

if ! jq -e 'any(.bar.statusIcons[]?; .id == "tailscale")' "$HOME/.config/caelestia/shell.json" >/dev/null; then
  config_tmp="$(mktemp)"
  jq '.bar.statusIcons |= (map(if .id == "network" then [{"id":"tailscale","enabled":true}, .] else [.] end) | add)' \
    "$HOME/.config/caelestia/shell.json" > "$config_tmp"
  mv "$config_tmp" "$HOME/.config/caelestia/shell.json"
fi

if [[ ! -d $PREFIX/cli-src/.git ]]; then
  git clone -q "${CAELESTIA_CLI_REPO:-https://github.com/caelestia-dots/cli.git}" "$PREFIX/cli-src"
fi
python -m venv "$PREFIX/cli-venv"
"$PREFIX/cli-venv/bin/pip" install --quiet "$PREFIX/cli-src"

install_payload "$ROOT/systemd/user/caelestia-shell.service" "$HOME/.config/systemd/user/caelestia-shell.service"
install_payload "$ROOT/systemd/user/caelestia-confetti.service" "$HOME/.config/systemd/user/caelestia-confetti.service"
install_payload "$ROOT/systemd/user/caelestia-rfkill-key.service" "$HOME/.config/systemd/user/caelestia-rfkill-key.service"
install_payload "$ROOT/payload/config/icons/Caelestia-MacOS/index.theme" "$HOME/.local/share/icons/Caelestia-MacOS/index.theme"
install_payload "$ROOT/thepiratefox.nullbar/manifest.json" "$HOME/.config/omarchy/plugins/thepiratefox.nullbar/manifest.json"
install_payload "$ROOT/thepiratefox.nullbar/Bar.qml" "$HOME/.config/omarchy/plugins/thepiratefox.nullbar/Bar.qml"

[[ -f $DOTFILES_DIR/config/hypr/bindings.lua ]] || {
  printf 'Dotfiles checkout has no config/hypr/bindings.lua\n' >&2
  exit 1
}
if [[ ! -f $STATE/bindings.omarchy.lua ]]; then
  sed "s#/home/esh#$HOME#g" "$DOTFILES_DIR/config/hypr/bindings.lua" > "$STATE/bindings.omarchy.lua"
fi
if [[ ! -f $STATE/bindings.caelestia.lua ]]; then
  { cat "$STATE/bindings.omarchy.lua"; printf '\n';
    sed "s#/home/esh#$HOME#g" "$ROOT/payload/config/hypr/bindings.caelestia-overlay.lua"; } > "$STATE/bindings.caelestia.lua"
fi
install_payload "$ROOT/payload/config/hypr/bindings.caelestia-overlay.lua" "$PREFIX/bindings.caelestia-overlay.lua"
install_payload "$ROOT/payload/config/hypr/bindings.island-overlay.lua" "$PREFIX/bindings.island-overlay.lua"
install_payload "$ROOT/payload/island/UsageCard.qml" "$PREFIX/island/UsageCard.qml"
install_payload "$ROOT/payload/island/ReminderView.qml" "$PREFIX/island/ReminderView.qml"
install_payload "$ROOT/payload/island/LyricsSection.qml" "$PREFIX/island/LyricsSection.qml"
install_payload "$ROOT/payload/island/PluginPicker.qml" "$PREFIX/island/PluginPicker.qml"
install_payload "$ROOT/payload/island/patch-island.py" "$PREFIX/island/patch-island.py" 755
# Lock screen designs for the Lock Designs plugin (macOS, Pill, Aurora, Island,
# Constellation, Glass). They go into its designs folder so the picker lists them.
# Nunito (SIL OFL) draws the Pill lock screen's rounded clock.
install_payload "$ROOT/payload/fonts/Nunito.ttf" "$HOME/.local/share/fonts/nunito/Nunito.ttf"
fc-cache -f "$HOME/.local/share/fonts" >/dev/null 2>&1 || true
install_payload "$ROOT/payload/lock/patch-lock-designs.py" "$PREFIX/lock/patch-lock-designs.py" 755
python3 "$PREFIX/lock/patch-lock-designs.py" "$HOME/.config/omarchy/plugins/io.github.smoothpixels.lock-designs" || true
for design in "$ROOT"/payload/lock/*.qml; do
  install_payload "$design" "$PREFIX/lock/$(basename "$design")"
  if [[ -d $HOME/.config/omarchy/lock-designs ]]; then
    install_payload "$design" "$HOME/.config/omarchy/lock-designs/$(basename "$design")"
  fi
done
install_payload "$ROOT/payload/polkit/PolkitAgent.qml" "$PREFIX/polkit/PolkitAgent.qml"
install_payload "$ROOT/payload/shell/sudo-island.sh" "$PREFIX/shell/sudo-island.sh"
install_payload "$ROOT/payload/bin/caelestia-askpass" "$HOME/.local/bin/caelestia-askpass" 755
install_payload "$ROOT/payload/bin/caelestia-rfkill-key" "$HOME/.local/bin/caelestia-rfkill-key" 755
if [[ ! -f /etc/udev/rules.d/70-caelestia-rfkill-key.rules || ! -f /etc/udev/hwdb.d/70-caelestia-rfkill-key.hwdb ]]; then
  echo "Airplane-mode key (island mode, HP EliteBook 845 G7), run:"
  echo "  sudo install -Dm644 $ROOT/payload/udev/70-caelestia-rfkill-key.rules /etc/udev/rules.d/70-caelestia-rfkill-key.rules"
  echo "  sudo install -Dm644 $ROOT/payload/udev/70-caelestia-rfkill-key.hwdb /etc/udev/hwdb.d/70-caelestia-rfkill-key.hwdb"
  echo "  sudo systemd-hwdb update && sudo udevadm trigger --subsystem-match=input --action=change"
fi
install_payload "$ROOT/payload/island/zapfast/ZapFastAddon.qml" "$PREFIX/island/zapfast/ZapFastAddon.qml"
install_payload "$ROOT/payload/island/zapfast/ZapFastPill.qml" "$PREFIX/island/zapfast/ZapFastPill.qml"
install_payload "$ROOT/payload/island/polkit/PolkitAddon.qml" "$PREFIX/island/polkit/PolkitAddon.qml"
install_payload "$ROOT/payload/island/polkit/PolkitView.qml" "$PREFIX/island/polkit/PolkitView.qml"
install_payload "$ROOT/payload/island/audio/AudioAddon.qml" "$PREFIX/island/audio/AudioAddon.qml"
install_payload "$ROOT/payload/island/audio/AudioView.qml" "$PREFIX/island/audio/AudioView.qml"
install_payload "$ROOT/payload/island/voxtype/VoxtypeAddon.qml" "$PREFIX/island/voxtype/VoxtypeAddon.qml"
install_payload "$ROOT/payload/island/voxtype/VoxtypePill.qml" "$PREFIX/island/voxtype/VoxtypePill.qml"
install_payload "$ROOT/payload/island/faceunlock/FaceUnlockAddon.qml" "$PREFIX/island/faceunlock/FaceUnlockAddon.qml"
install_payload "$ROOT/payload/island/faceunlock/FaceUnlockPill.qml" "$PREFIX/island/faceunlock/FaceUnlockPill.qml"
install_payload "$ROOT/payload/island/faceunlock/FaceGlyph.qml" "$PREFIX/island/faceunlock/FaceGlyph.qml"
install_payload "$ROOT/payload/island/updates/UpdatesAddon.qml" "$PREFIX/island/updates/UpdatesAddon.qml"
# Storage card (SUPER + Z): the notch grows into a dithered storage bar, drawn by a GPU shader
# (Dither/). Every file of the addon, including the compiled .qsb shaders, is installed as it is.
while IFS= read -r f; do
  rel=${f#"$ROOT/payload/island/storage/"}
  mode=644; [[ $rel == *.sh ]] && mode=755
  install_payload "$f" "$PREFIX/island/storage/$rel" "$mode"
done < <(find "$ROOT/payload/island/storage" -type f)
if [[ $(cat "$STATE/mode" 2>/dev/null || true) == omarchy ]]; then
  cp -a "$STATE/bindings.omarchy.lua" "$HOME/.config/hypr/bindings.lua"
elif [[ $(cat "$STATE/mode" 2>/dev/null || true) == island ]]; then
  { cat "$STATE/bindings.omarchy.lua"; printf '\n'; cat "$PREFIX/bindings.island-overlay.lua"; } > "$HOME/.config/hypr/bindings.lua"
else
  cp -a "$STATE/bindings.caelestia.lua" "$HOME/.config/hypr/bindings.lua"
fi
trap - EXIT

install_payload "$ROOT/hooks/theme-set.d/50-caelestia-scheme" "$HOME/.config/omarchy/hooks/theme-set.d/50-caelestia-scheme" 755
# Renamed to zz-fire-confetti so it runs last; drop the old name.
rm -f "$HOME/.config/omarchy/hooks/post-update.d/fire-confetti"
for hook in "$ROOT"/hooks/post-update.d/*; do
  install_payload "$hook" "$HOME/.config/omarchy/hooks/post-update.d/$(basename "$hook")" 755
done

"$HOME/.config/omarchy/bridges/caelestia/omarchy-wallpaper-to-caelestia" || true
if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
  hyprctl reload >/dev/null 2>&1 || true
fi
systemctl --user daemon-reload >/dev/null 2>&1 || true
systemctl --user enable --now caelestia-confetti.service >/dev/null 2>&1 || true
if [[ -f $HOME/.config/systemd/user/caelestia-shell.service ]]; then
  "$HOME/.local/bin/caelestia-on" || true
fi
printf 'Installed the complete Caelestia integration.\n'
