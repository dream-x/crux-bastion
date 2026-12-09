#!/bin/sh
# Rebuild the agent image with the newest Go, Rust, uv and agent CLIs, then recreate the
# container. tmux sessions live inside it, so they end here: run when nothing is mid-task.
# Usage: examples/update.sh            (from anywhere; paths are relative to this script)
# Unattended: cron line   0 4 * * 1  /path/to/crux-bastion/examples/update.sh
set -eu
cd "$(dirname "$0")"
docker compose build --pull --build-arg "REFRESH=$(date +%s)"
docker compose up -d
docker image prune -f >/dev/null
