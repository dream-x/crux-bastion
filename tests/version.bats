#!/usr/bin/env bats
#
# The three layers live on three machines and are installed separately, so each carries
# its version itself. They must agree with VERSION and with the changelog, or `cx doctor`
# reports drift that is not there and a release publishes the wrong notes.

ROOT="$BATS_TEST_DIRNAME/.."

version() { cat "$ROOT/VERSION"; }

@test "VERSION is a plain semver" {
	[[ "$(version)" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

@test "lab, lab-host and cx all carry VERSION" {
	v=$(version)
	grep -qx "LAB_VERSION=$v" "$ROOT/bin/lab"
	grep -qx "LH_VERSION=$v" "$ROOT/bin/lab-host"
	grep -qx "set -g __cx_version $v" "$ROOT/fish/cx.fish"
}

@test "the changelog has an entry for VERSION" {
	grep -qx "## $(version)" "$ROOT/CHANGELOG.md"
}
