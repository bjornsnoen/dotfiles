# shellcheck shell=bash

run_segment() {
  [ "${TMUX_POWERLINE_SEG_CODEX_QUOTA_DISABLED:-}" = "true" ] && return 0
  local binary="$HOME/.tmux/plugins/tmux-codex/bin/codex-quota"
  [ -x "$binary" ] || return 0
  "$binary"
}
