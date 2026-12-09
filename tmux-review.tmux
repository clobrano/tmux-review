#!/usr/bin/env bash
set -euo pipefail
plugin_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

tmux_option() {
  tmux show-option -gqv "$1" 2>/dev/null || true
}

agent_key="$(tmux_option @tmux-review-agent-key)"
comment_key="$(tmux_option @tmux-review-comment-key)"
review_key="$(tmux_option @tmux-review-review-key)"
agent_command="$(tmux_option @tmux-review-agent-command)"
agent_key="${agent_key:-a}"
comment_key="${comment_key:-c}"
review_key="${review_key:-r}"

if [[ -n "$agent_command" ]]; then
  tmux bind-key "$agent_key" split-window -h -l 40% -c '#{pane_current_path}' "$agent_command"
else
  tmux bind-key "$agent_key" run-shell -b "'$plugin_root/bin/tmux-review-agent' '#{pane_id}'"
fi

tmux bind-key "$comment_key" send-keys -X copy-pipe-no-clear \
  "$plugin_root/bin/tmux-comment '#{pane_id}' '#{window_panes}'"
review_script="$plugin_root/bin/tmux-review"
tmux bind-key "$review_key" display-menu -T 'Open review in' \
  'Split' 1 "split-window -h -l 40% -c '#{pane_current_path}' \"$review_script #{pane_id}\"" \
  'Popup' 2 "display-popup -EE -w 95% -h 95% \"$review_script #{pane_id}\"" \
  'Window' 3 "new-window -a -c '#{pane_current_path}' \"$review_script #{pane_id}\""
