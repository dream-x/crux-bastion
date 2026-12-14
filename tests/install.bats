#!/usr/bin/env bats
#
# Tests for install.sh. The client half writes into a throwaway XDG_CONFIG_HOME. The host
# half runs for real against a throwaway HOME: ssh is a shim that drops the host name and
# runs the remote command locally, and the repository is cloned from this very checkout,
# so the remote script — clone, checkout, link — is exercised as it is.

bats_require_minimum_version 1.5.0

setup() {
	load helpers
	ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	INSTALL="$ROOT/install.sh"
	need_tool git

	mkdir -p "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/home"
	cat >"$BATS_TEST_TMPDIR/bin/ssh" <<'STUB'
#!/bin/sh
# drop the host, run the rest the way the remote login shell would: as one string
shift
printf 'ssh %s\n' "$*" >>"$STUB_LOG"
exec sh -c "$*"
STUB
	chmod +x "$BATS_TEST_TMPDIR/bin/ssh"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
	export PATH
	STUB_LOG="$BATS_TEST_TMPDIR/stub.log"
	export STUB_LOG
	HOME="$BATS_TEST_TMPDIR/home"
	export HOME
	# the commit under test, whatever branch or detached state the checkout is in
	REF=$(git -C "$ROOT" rev-parse HEAD)
}

@test "client links cx and its completions into fish's config" {
	XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/config" run "$INSTALL" client
	[ "$status" -eq 0 ]
	[ "$(readlink "$BATS_TEST_TMPDIR/config/fish/functions/cx.fish")" = "$ROOT/fish/cx.fish" ]
	[ "$(readlink "$BATS_TEST_TMPDIR/config/fish/completions/cx.fish")" = "$ROOT/fish/completions/cx.fish" ]
	# a second run is an update, not an error
	XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/config" run "$INSTALL" client
	[ "$status" -eq 0 ]
}

@test "host clones the repository, checks out the ref and links lab-host" {
	run "$INSTALL" host testhost --repo "$ROOT" --ref "$REF"
	[ "$status" -eq 0 ]
	[ "$(git -C "$HOME/crux-bastion" rev-parse HEAD)" = "$REF" ]
	[ "$(readlink "$HOME/bin/lab-host")" = "$HOME/crux-bastion/bin/lab-host" ]
	[ -x "$HOME/bin/lab-host" ]
	# ~/bin is not on this PATH, so the hint for ~/.zshenv is printed
	[[ "$output" == *'export PATH="$HOME/bin:$PATH"'* ]]
}

@test "host run again updates the existing clone" {
	run "$INSTALL" host testhost --repo "$ROOT" --ref "$REF"
	[ "$status" -eq 0 ]
	run "$INSTALL" host testhost --repo "$ROOT" --ref "$REF" --dir "~/crux-bastion"
	[ "$status" -eq 0 ]
	[ "$(git -C "$HOME/crux-bastion" rev-parse HEAD)" = "$REF" ]
}

@test "host takes a custom directory and survives a quote in it" {
	run "$INSTALL" host testhost --repo "$ROOT" --ref "$REF" --dir "$HOME/it's here"
	[ "$status" -eq 0 ]
	[ "$(readlink "$HOME/bin/lab-host")" = "$HOME/it's here/bin/lab-host" ]
}

@test "host without a host name, or with an unknown option, exits 2" {
	run "$INSTALL" host
	[ "$status" -eq 2 ]
	run "$INSTALL" host testhost --frobnicate
	[ "$status" -eq 2 ]
	[ ! -e "$STUB_LOG" ]
}

@test "no command prints the usage and exits 2" {
	run "$INSTALL"
	[ "$status" -eq 2 ]
	[[ "$output" == *"install.sh client"* ]]
}
