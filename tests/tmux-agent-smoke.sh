#!/usr/bin/env bash
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

cat > "$tmp/bin/tmux" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
case "$1" in
  display)
    format=${!#}
    case "$format" in
      '#{pane_current_command}') printf '%s\n' "$TMUX_REVIEW_TEST_PANE_COMMAND" ;;
      '#{pane_current_path}') printf '%s\n' "$TMUX_REVIEW_TEST_PANE_PATH" ;;
      *) printf 'unexpected format: %s\n' "$format" >&2; exit 2 ;;
    esac
    ;;
  split-window)
    printf '%s\n' "${!#}" > "$TMUX_REVIEW_TEST_SPLIT_COMMAND"
    ;;
  display-message)
    printf '%s\n' "$*" > "$TMUX_REVIEW_TEST_MESSAGE"
    ;;
  *) printf 'unexpected tmux command: %s\n' "$1" >&2; exit 2 ;;
esac
MOCK
chmod +x "$tmp/bin/tmux"
export PATH="$tmp/bin:$PATH"
export TMUX_REVIEW_TEST_PANE_PATH="$tmp/project"
export TMUX_REVIEW_TEST_SPLIT_COMMAND="$tmp/split-command"
export TMUX_REVIEW_TEST_MESSAGE="$tmp/message"

assert_launch() {
  export TMUX_REVIEW_TEST_PANE_COMMAND=$1
  "$repo/bin/tmux-review-agent" %3
  grep -Fxq -- "$2" "$TMUX_REVIEW_TEST_SPLIT_COMMAND"
}

assert_launch codex 'codex fork --last'
assert_launch pi "'$repo/bin/tmux-review-pi-fork'"
assert_launch claude 'claude --continue --fork-session'
assert_launch gemini 'gemini --resume latest'

export TMUX_REVIEW_TEST_PANE_COMMAND=zsh
rm -f "$TMUX_REVIEW_TEST_SPLIT_COMMAND"
"$repo/bin/tmux-review-agent" %3
test ! -e "$TMUX_REVIEW_TEST_SPLIT_COMMAND"
grep -Fq -- 'display-message' "$TMUX_REVIEW_TEST_MESSAGE"
grep -Fq -- 'no agent command configured' "$TMUX_REVIEW_TEST_MESSAGE"
printf 'tmux agent smoke test passed\n'
