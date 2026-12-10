#!/bin/sh
# Rebuild the agent image with the newest Go, Rust, uv and agent CLIs, then recreate the
# container. tmux sessions live inside it, so they end here: run when nothing is mid-task.
# Usage: examples/update.sh            (from anywhere; paths are relative to this script)
# Unattended: cron line   0 4 * * 1  /path/to/crux-bastion/examples/update.sh
set -eu
# cron starts with a bare PATH, without Homebrew's docker (and Colima's) on macOS
PATH=$PATH:/usr/local/bin:/opt/homebrew/bin
export PATH
cd "$(dirname "$0")"
docker compose build --pull --build-arg "REFRESH=$(date +%s)"
docker compose up -d
# only the superseded images of this stack, by the label the Dockerfile sets; a bare
# `docker image prune` would also take every other project's dangling images
docker image prune -f --filter label=org.crux-bastion.image=agents >/dev/null
