#!/bin/sh
# install.sh — put crux-bastion on your machine and on the container host.
#
#   ./install.sh client
#       Symlinks cx and its completions into fish's config, so a `git pull` of this
#       checkout updates them.
#
#   ./install.sh host <ssh-host> [--ref <git-ref>] [--dir <path>] [--repo <url>] [--start]
#       On the host, over ssh: clones the repository (or updates the clone) at --dir
#       (default ~/crux-bastion), checks out --ref, and links ~/bin/lab-host to it. The
#       container mounts bin/ and tmux/ of that same clone (examples/compose.yaml), so
#       the host and the container always run one version. --start then pulls the image
#       and (re)creates the container with examples/update.sh.
#
#       --ref defaults to the release tag of this checkout (v$(cat VERSION)) when that tag
#       is published, otherwise to main: client and host end up on the same version.
#
# Re-running either form is safe: it is how you update.
set -eu

here=$(cd "$(dirname "$0")" && pwd)

die() {
	printf 'install: %s\n' "$1" >&2
	exit "${2:-1}"
}

usage() {
	sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
}

# $1 as one single-quoted shell word, for the command line ssh hands to the remote shell
q() {
	printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

install_client() {
	fish_dir=${XDG_CONFIG_HOME:-$HOME/.config}/fish
	mkdir -p "$fish_dir/functions" "$fish_dir/completions"
	ln -sfn "$here/fish/cx.fish" "$fish_dir/functions/cx.fish"
	ln -sfn "$here/fish/completions/cx.fish" "$fish_dir/completions/cx.fish"
	printf 'install: cx -> %s\n' "$fish_dir/functions/cx.fish"
	printf 'install: completions -> %s\n' "$fish_dir/completions/cx.fish"
	command -v fish >/dev/null 2>&1 || printf 'install: note: fish is not installed here\n' >&2
	printf 'install: next: set -Ux CX_HOST <ssh-alias>; cx doctor\n'
}

# The release tag matching this checkout, if it is published; main otherwise.
default_ref() {
	tag=v$(cat "$here/VERSION")
	if git -C "$here" ls-remote --exit-code --tags origin "refs/tags/$tag" >/dev/null 2>&1; then
		printf '%s' "$tag"
	else
		printf 'main'
	fi
}

install_host() {
	[ $# -ge 1 ] || die "host needs an ssh host: install.sh host <ssh-host>" 2
	host=$1
	shift
	ref=
	# expanded on the host, by the remote script: the host's home, not this machine's
	# shellcheck disable=SC2088
	dir='~/crux-bastion'
	repo=https://github.com/dream-x/crux-bastion.git
	start=
	while [ $# -gt 0 ]; do
		case $1 in
		--ref | --dir | --repo)
			[ $# -ge 2 ] || die "$1 needs a value" 2
			case $1 in
			--ref) ref=$2 ;;
			--dir) dir=$2 ;;
			--repo) repo=$2 ;;
			esac
			shift 2
			;;
		--start)
			start=1
			shift
			;;
		*) die "unknown option: $1" 2 ;;
		esac
	done
	[ -n "$ref" ] || ref=$(default_ref)
	printf 'install: %s: %s at %s\n' "$host" "$ref" "$dir"

	# The remote side is plain sh fed on stdin; its arguments travel quoted, because
	# ssh joins them into one string for the remote login shell (zsh on a Mac).
	# shellcheck disable=SC2016 # expanded by the remote sh, not here
	ssh "$host" sh -s -- "$(q "$dir")" "$(q "$ref")" "$(q "$repo")" "$(q "$start")" <<'REMOTE'
set -eu
dir=$1 ref=$2 repo=$3 start=$4
case $dir in
'~') dir=$HOME ;;
'~/'*) dir=$HOME/${dir#\~/} ;;
esac
command -v git >/dev/null 2>&1 || { echo "install: git is not installed on the host" >&2; exit 1; }

if [ -d "$dir/.git" ]; then
	git -C "$dir" fetch --quiet --tags --force origin
else
	git clone --quiet "$repo" "$dir"
fi
# a branch follows origin; a tag or a commit is checked out as it is
if git -C "$dir" show-ref --verify --quiet "refs/remotes/origin/$ref"; then
	git -C "$dir" checkout --quiet -B "$ref" "origin/$ref"
else
	git -C "$dir" checkout --quiet --detach "$ref"
fi
echo "install: checked out $(git -C "$dir" describe --tags --always)"

mkdir -p "$HOME/bin"
ln -sfn "$dir/bin/lab-host" "$HOME/bin/lab-host"
echo "install: lab-host -> $HOME/bin/lab-host"

if [ -n "$start" ]; then
	"$dir/examples/update.sh"
fi
REMOTE

	# A non-interactive ssh is what cx uses, and its PATH is the one that matters: on
	# a Mac that comes from ~/.zshenv, not from ~/.zshrc.
	if ssh "$host" 'command -v lab-host' >/dev/null 2>&1; then
		printf 'install: lab-host is on the PATH of a non-interactive ssh\n'
	else
		printf 'install: lab-host is not on PATH for ssh yet: add to ~/.zshenv on the host\n' >&2
		# shellcheck disable=SC2016 # a line to paste, printed as it is
		printf '           export PATH="$HOME/bin:$PATH"\n' >&2
	fi
}

case ${1:-} in
client)
	shift
	[ $# -eq 0 ] || die "client takes no arguments" 2
	install_client
	;;
host)
	shift
	install_host "$@"
	;;
-h | --help)
	usage
	;;
*)
	usage >&2
	exit 2
	;;
esac
