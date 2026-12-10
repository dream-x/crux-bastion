#!/bin/sh
# Smoke test of the agent image: everything the README promises is there and usable by the
# user the agents run as. CI runs it before pushing; by hand:
#   docker run --rm -v "$PWD/bin/lab:/usr/local/bin/lab:ro" \
#     -v "$PWD/tmux/lab.tmux.conf:/etc/tmux.conf:ro" \
#     -v "$PWD/examples/smoke-test.sh:/smoke-test.sh:ro" <image> sh /smoke-test.sh
set -eu

step() { printf '== %s\n' "$*"; }

step "runs as node"
[ "$(id -un)" = node ]

step "tools on PATH"
for tool in tmux git gh jq rg fd sqlite3 go gofmt cargo rustc rustfmt uv trz tsz \
	node npm claude codex copilot gemini qwen lab; do
	command -v "$tool" >/dev/null || { echo "missing: $tool" >&2; exit 1; }
done
go version
cargo --version
uv --version
claude --version
codex --version

# a native binary that npm failed to fetch shows up as "exec format error" right here
step "agent CLIs start"
for agent in copilot gemini qwen; do
	"$agent" --version >/dev/null
done

step "toolchains writable by node"
[ -w "$CARGO_HOME" ] && [ -w "$RUSTUP_HOME" ]
[ -w /usr/local/lib/node_modules ]
tmp=$(mktemp -d)
cargo new -q --vcs none "$tmp/probe"
(cd "$tmp/probe" && cargo add -q itoa && cargo build -q)
rm -rf "$tmp"

step "lab works"
lab --help >/dev/null
lab ls

step "tmux loads the bindings"
tmux -L smoke new -d -s smoke
tmux -L smoke list-keys -T prefix U | grep -q 'lab up'
tmux -L smoke list-keys -T prefix D | grep -q display-popup
tmux -L smoke kill-server

step "ok"
