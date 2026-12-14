#!/bin/sh
# Smoke test of the agent image: everything the README promises is there and usable by the
# user the agents run as. CI runs it before pushing; by hand:
#   docker run --rm -v "$PWD/bin:/opt/crux/bin:ro" -v "$PWD/tmux:/opt/crux/tmux:ro" \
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

# The one-shot flags `lab run` relies on. Agents update every week, and a renamed flag
# would otherwise surface as a confusing failure on someone's laptop: here it stops the
# image from being published. lab passes `-p <text>` to all of them but codex, which gets
# `codex exec --skip-git-repo-check -- <text>`.
step "one-shot flags lab run uses"
has_flag() {
	# $1: the help text, $2: the flag as the help spells it
	printf '%s\n' "$1" | grep -qE -- "(^|[[:space:],])$2([[:space:],=]|\$)" || {
		echo "missing flag $2" >&2
		return 1
	}
}
for agent in claude copilot gemini qwen; do
	echo "$agent -p"
	has_flag "$("$agent" --help 2>&1)" -p
done
echo "codex exec --skip-git-repo-check"
has_flag "$(codex exec --help 2>&1)" --skip-git-repo-check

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
# the agents compose.yaml configures are what this image installs; the directories
# compose mounts are not mounted here, so the doctor gets writable stand-ins
work=$(mktemp -d)
LAB_AGENTS="claude codex copilot gemini qwen" LAB_WORKDIR="$work" \
	LAB_UPLOAD_DIR="$work/upload" lab doctor
rm -rf "$work"

step "tmux loads the bindings"
tmux -L smoke new -d -s smoke
tmux -L smoke list-keys -T prefix U | grep -q 'lab up'
tmux -L smoke list-keys -T prefix D | grep -q display-popup
tmux -L smoke kill-server

step "ok"
