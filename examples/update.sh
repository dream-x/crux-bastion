#!/bin/sh
# Fetch the newest agent image (Go, Rust, uv and agent CLIs at their latest versions), then
# recreate the container. tmux sessions live inside it, so they end here: run when nothing
# is mid-task.
#
# The image comes from ghcr.io, where CI rebuilds it every Monday for arm64 and amd64.
# With --build, or when the pull fails (no network to ghcr.io, a fork without the image),
# it is built locally from the Dockerfile instead.
#
# Usage: examples/update.sh [--build]   (from anywhere; paths are relative to this script)
# Unattended: cron line   0 6 * * 1  /path/to/crux-bastion/examples/update.sh
set -eu
# cron starts with a bare PATH, without Homebrew's docker (and Colima's) on macOS
PATH=$PATH:/usr/local/bin:/opt/homebrew/bin
export PATH
cd "$(dirname "$0")"
build() {
	docker compose build --pull --build-arg "REFRESH=$(date +%s)"
}
case ${1:-} in
--build) build ;;
'') docker compose pull || {
	echo "update: pull failed, building locally" >&2
	build
} ;;
*)
	echo "usage: update.sh [--build]" >&2
	exit 2
	;;
esac
docker compose up -d --no-build
# only the superseded images of this stack, by the label the Dockerfile sets; a bare
# `docker image prune` would also take every other project's dangling images
docker image prune -f --filter label=org.crux-bastion.image=agents >/dev/null
