#!/usr/bin/env bash
set -euo pipefail
repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/project"

cat > "$tmp/bin/pi" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$@" > "$TMUX_REVIEW_TEST_PI_ARGS"
MOCK
chmod +x "$tmp/bin/pi"
export PATH="$tmp/bin:$PATH"
export HOME="$tmp/home"
export PI_CODING_AGENT_DIR="$tmp/pi-agent"
export TMUX_REVIEW_TEST_PI_ARGS="$tmp/pi-args"
unset PI_CODING_AGENT_SESSION_DIR

cwd="$tmp/project"
encoded_cwd="${cwd#/}"
encoded_cwd="${encoded_cwd//\//-}"
session_dir="$PI_CODING_AGENT_DIR/sessions/--$encoded_cwd--"
mkdir -p "$session_dir"
old_session="$session_dir/2025-01-01T00-00-00-000Z_old.jsonl"
new_session="$session_dir/2025-02-01T00-00-00-000Z_new.jsonl"
printf '{}\n' > "$old_session"
printf '{}\n' > "$new_session"
touch -t 202501010000 "$old_session"
touch -t 202502010000 "$new_session"

(cd "$cwd" && "$repo/bin/tmux-review-pi-fork")
grep -Fxq -- '--fork' "$TMUX_REVIEW_TEST_PI_ARGS"
grep -Fxq -- "$new_session" "$TMUX_REVIEW_TEST_PI_ARGS"

rm -rf "$session_dir"
(cd "$cwd" && "$repo/bin/tmux-review-pi-fork")
grep -Fxq -- '--continue' "$TMUX_REVIEW_TEST_PI_ARGS"

# named session: the fork inherits the name with a -fork-HH:MM suffix
mkdir -p "$session_dir"
named_session="$session_dir/2025-05-01T00-00-00-000Z_named.jsonl"
printf '{"type":"session"}\n{"type":"session_info","name":"auth refactor"}\n' > "$named_session"
touch -t 202505010000 "$named_session"
(cd "$cwd" && "$repo/bin/tmux-review-pi-fork")
grep -Fxq -- '--fork' "$TMUX_REVIEW_TEST_PI_ARGS"
grep -Fxq -- "$named_session" "$TMUX_REVIEW_TEST_PI_ARGS"
grep -Fxq -- '-n' "$TMUX_REVIEW_TEST_PI_ARGS"
grep -Eq -- '^auth refactor-fork-[0-9]{2}:[0-9]{2}$' "$TMUX_REVIEW_TEST_PI_ARGS"

# explicitly cleared name: fork without -n
printf '{"type":"session_info","name":""}\n' >> "$named_session"
(cd "$cwd" && "$repo/bin/tmux-review-pi-fork")
grep -Fxq -- '--fork' "$TMUX_REVIEW_TEST_PI_ARGS"
grep -Fxq -- "$named_session" "$TMUX_REVIEW_TEST_PI_ARGS"
! grep -Fxq -- '-n' "$TMUX_REVIEW_TEST_PI_ARGS"

mkdir -p "$session_dir" "$tmp/custom-sessions"
printf '{}\n' > "$session_dir/2025-03-01T00-00-00-000Z_custom.jsonl"
printf '{}\n' > "$tmp/custom-sessions/2025-04-01T00-00-00-000Z_custom.jsonl"
export PI_CODING_AGENT_SESSION_DIR="$tmp/custom-sessions"
(cd "$cwd" && "$repo/bin/tmux-review-pi-fork")
grep -Fxq -- '--continue' "$TMUX_REVIEW_TEST_PI_ARGS"
printf 'tmux Pi fork smoke test passed\n'
