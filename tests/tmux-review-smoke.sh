#!/usr/bin/env bash
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

cat > "$tmp/bin/tmux" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
command=$1
shift
case "$command" in
  capture-pane) printf 'captured pane output\n' ;;
  display)
    case " $* " in
      *'#{window_panes}'*) printf '%s\n' "${TMUX_REVIEW_TEST_WINDOW_PANES:-1}" ;;
      *'#{pane_id}'*) cat "$TMUX_REVIEW_TEST_CURRENT_PANE" ;;
      *) exit 2 ;;
    esac
    ;;
  display-panes)
    printf '%s\n' "$*" > "$TMUX_REVIEW_TEST_DISPLAY_PANES"
    printf '%s\n' "$TMUX_REVIEW_TEST_SELECTED_PANE" > "$TMUX_REVIEW_TEST_CURRENT_PANE"
    ;;
  list-panes) cat "$TMUX_REVIEW_TEST_LIST_PANES" ;;
  load-buffer) cp "${!#}" "$TMUX_REVIEW_TEST_PASTE" ;;
  paste-buffer) printf '%s\n' "$*" > "$TMUX_REVIEW_TEST_ARGS" ;;
  select-window) : ;;
  select-pane) printf '%s\n' "$*" > "$TMUX_REVIEW_TEST_SELECT_PANE" ;;
  *) printf 'unexpected tmux command: %s\n' "$command" >&2; exit 2 ;;
esac
MOCK
cat > "$tmp/bin/mock-editor" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ "$1" == --wait ]]
file=${@: -1}
awk 'NR == 1 { print; print "Please inspect the reset path."; next } { print }' "$file" > "$file.tmp"
mv "$file.tmp" "$file"
MOCK
cat > "$tmp/bin/git" <<'MOCK'
#!/usr/bin/env bash
printf 'Git should not be needed for a non-Neovim editor\n' >&2
exit 1
MOCK
chmod +x "$tmp/bin/tmux" "$tmp/bin/mock-editor" "$tmp/bin/git"

export PATH="$tmp/bin:$PATH"
export XDG_STATE_HOME="$tmp/state"
export VISUAL='mock-editor --wait'
export TMUX_REVIEW_TEST_PASTE="$tmp/pasted"
export TMUX_REVIEW_TEST_ARGS="$tmp/paste-args"
export TMUX_REVIEW_TEST_DISPLAY_PANES="$tmp/display-panes"
export TMUX_REVIEW_TEST_CURRENT_PANE="$tmp/current-pane"
export TMUX_REVIEW_TEST_LIST_PANES="$tmp/list-panes"
export TMUX_REVIEW_TEST_SELECT_PANE="$tmp/select-pane"
unset TMUX_PANE  # keep pane detection deterministic when run inside tmux
printf '%%1\n' > "$TMUX_REVIEW_TEST_LIST_PANES"
printf '%%1\n' > "$TMUX_REVIEW_TEST_CURRENT_PANE"
"$repo/bin/tmux-review" %1

[[ "$(<"$TMUX_REVIEW_TEST_PASTE")" == 'Please inspect the reset path.' ]]
grep -Fq 'captured pane output' "$tmp/state/tmux-review/"pane*/*.log
grep -Fq -- '-t %1' "$TMUX_REVIEW_TEST_ARGS"
grep -Fq -- '-t %1' "$TMUX_REVIEW_TEST_SELECT_PANE"
[[ ! -d "$tmp/state/tmux-review/.git" ]]

export TMUX_REVIEW_TEST_WINDOW_PANES=2
export TMUX_REVIEW_TEST_SELECTED_PANE=%2
"$repo/bin/tmux-review" %1
[[ "$(<"$TMUX_REVIEW_TEST_DISPLAY_PANES")" == '-d 0' ]]
grep -Fq -- '-t %2' "$TMUX_REVIEW_TEST_ARGS"
grep -Fq -- '-t %2' "$TMUX_REVIEW_TEST_SELECT_PANE"
printf 'tmux-review smoke test passed\n'

# Split mode: the review editor runs in a second pane of the source window.
# That pane is skipped, so comments go straight to the source pane.
rm -f "$TMUX_REVIEW_TEST_DISPLAY_PANES"
printf '%%1\n%%2\n' > "$TMUX_REVIEW_TEST_LIST_PANES"
export TMUX_PANE=%2
"$repo/bin/tmux-review" %1
unset TMUX_PANE
[[ ! -e "$TMUX_REVIEW_TEST_DISPLAY_PANES" ]]
grep -Fq -- '-t %1' "$TMUX_REVIEW_TEST_ARGS"
grep -Fq -- '-t %1' "$TMUX_REVIEW_TEST_SELECT_PANE"
printf 'tmux-review split smoke test passed\n'

# Neovim editor: each review gets its own session folder and git repository.
cat > "$tmp/bin/git" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$TMUX_REVIEW_TEST_GIT_CALLS"
MOCK
cat > "$tmp/bin/nvim" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ "$1" == --cmd ]]
printf '%s\n' "$PWD" > "$TMUX_REVIEW_TEST_NVIM_CWD"
file=${@: -1}
[[ -f "$file" && -f "$TMUX_REVIEW_ANSI" ]]
MOCK
chmod +x "$tmp/bin/git" "$tmp/bin/nvim"
export VISUAL=nvim
export TMUX_REVIEW_TEST_GIT_CALLS="$tmp/git-calls"
export TMUX_REVIEW_TEST_NVIM_CWD="$tmp/nvim-cwd"
: > "$TMUX_REVIEW_TEST_GIT_CALLS"

"$repo/bin/tmux-review" %1
read -r _ _ dir1 <<< "$(head -n1 "$TMUX_REVIEW_TEST_GIT_CALLS")"
[[ $(<"$TMUX_REVIEW_TEST_NVIM_CWD") == "$dir1" ]]
[[ -f "$dir1/$(basename "$dir1").log" ]]
[[ -z "$(find "$dir1" -name '*.ansi' -print -quit)" ]]

sleep 1  # session names use the current second
"$repo/bin/tmux-review" %1
mapfile -t calls < "$TMUX_REVIEW_TEST_GIT_CALLS"
((${#calls[@]} == 2))
[[ ${calls[0]} != "${calls[1]}" ]]
[[ ! -d "$tmp/state/tmux-review/.git" ]]
printf 'tmux-review session smoke test passed\n'
