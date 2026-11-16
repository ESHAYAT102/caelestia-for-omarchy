# Sourced by interactive bash and zsh (see caelestia-mode island): in island
# mode `sudo` asks for its password in the island instead of on the terminal.
# Other modes, scripts and flags that already say how to ask are left alone.
sudo() {
  local mode
  mode=$(cat "$HOME/.local/state/caelestia-mode/mode" 2>/dev/null)
  if [ "$mode" = island ] && [ -t 0 ] && [ -x "$HOME/.local/bin/caelestia-askpass" ] \
     && [ -n "${WAYLAND_DISPLAY:-}" ]; then
    local arg
    for arg in "$@"; do
      case "$arg" in -S|--stdin|-A|--askpass|-n|--non-interactive|-h|--help|-V|--version|-l|--list|-k|-K) command sudo "$@"; return ;; esac
      [ "$arg" = -- ] && break
    done
    SUDO_ASKPASS="$HOME/.local/bin/caelestia-askpass" command sudo -A "$@"
  else
    command sudo "$@"
  fi
}
