#!/usr/bin/env bats
#
# End-to-end: a real container, a real tmux, the real lab-host, lab and cx. Everything
# the unit tests replace with stubs is real here — docker exec, the TTY handling, tmux's
# target resolution, the remote shell's word splitting. Only ssh is a shim that runs the
# remote command locally, through sh, the way the remote login shell would.
#
# Needs a working docker; CI runs it as its own job (.github/workflows/test.yml):
#   LAB_E2E=1 bats tests/e2e
# Without LAB_E2E every test skips: it starts containers, so it is never a side effect
# of a plain `bats tests`.

bats_require_minimum_version 1.5.0

IMAGE=crux-bastion-e2e
CONTAINER=crux-e2e

setup_file() {
	[ -n "${LAB_E2E:-}" ] || return 0
	ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
	docker build -q -t "$IMAGE" "$BATS_TEST_DIRNAME" >/dev/null
	docker rm -f "$CONTAINER" "$CONTAINER-stopped" >/dev/null 2>&1 || true
	docker run -d --name "$CONTAINER" \
		-e LAB_AGENTS='echo-agent exit-agent' \
		-v "$ROOT/bin:/opt/crux/bin:ro" -v "$ROOT/tmux:/opt/crux/tmux:ro" \
		"$IMAGE" >/dev/null
	docker create --name "$CONTAINER-stopped" "$IMAGE" >/dev/null
}

teardown_file() {
	[ -n "${LAB_E2E:-}" ] || return 0
	docker rm -f "$CONTAINER" "$CONTAINER-stopped" >/dev/null 2>&1 || true
}

setup() {
	[ -n "${LAB_E2E:-}" ] || skip "end-to-end tests run with LAB_E2E=1 (they need docker)"
	load ../helpers
	ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
	LABHOST="$ROOT/bin/lab-host"
	LAB_CONTAINER=$CONTAINER
	export LAB_CONTAINER
	unset LAB_DRY_RUN
	# every test starts with no sessions
	docker exec "$CONTAINER" tmux kill-server >/dev/null 2>&1 || true

	# ssh for cx: drop the options and the host, run the command the way the remote
	# login shell would, with lab-host on its PATH
	mkdir -p "$BATS_TEST_TMPDIR/bin"
	cat >"$BATS_TEST_TMPDIR/bin/ssh" <<'STUB'
#!/bin/sh
while [ $# -gt 0 ]; do
	case $1 in
	-o) shift 2 ;;
	-t) shift ;;
	*) break ;;
	esac
done
shift
exec sh -c "$*"
STUB
	chmod +x "$BATS_TEST_TMPDIR/bin/ssh"
	CX_PATH="$BATS_TEST_TMPDIR/bin:$ROOT/bin:$PATH"
}

# Create a session for real: attach needs a terminal, so it runs under script(1), and
# once tmux has the session the client is detached from inside the container.
make_session() {
	(tty_run "$LABHOST" attach "$1" </dev/null >/dev/null 2>&1 &)
	for _ in $(seq 50); do
		docker exec "$CONTAINER" tmux has-session -t "=$1" 2>/dev/null && break
		sleep 0.2
	done
	docker exec "$CONTAINER" tmux has-session -t "=$1"
	docker exec "$CONTAINER" tmux detach-client -s "=$1" 2>/dev/null || true
}

@test "ls with no sessions says so and exits 0" {
	run --separate-stderr "$LABHOST" ls
	[ "$status" -eq 0 ]
	[[ "$stderr" == *"lab: no sessions"* ]]
}

@test "attach creates a session in the workdir that ls then lists" {
	make_session work
	run --separate-stderr "$LABHOST" ls
	[ "$status" -eq 0 ]
	[[ "$output" == "work: 1 windows"* ]]
	# a pane target: `=work` alone does not resolve to the session there, `=work:` does
	run docker exec "$CONTAINER" tmux display-message -p -t =work: '#{pane_current_path}'
	echo "tmux says: $output"
	[ "$output" = /workspace ]
}

@test "kill takes the exact session only, never a prefix match" {
	make_session work
	run --separate-stderr "$LABHOST" kill wor
	[ "$status" -eq 1 ]
	[[ "$stderr" == *"no such session: wor"* ]]
	docker exec "$CONTAINER" tmux has-session -t =work

	run "$LABHOST" kill work
	[ "$status" -eq 0 ]
	run docker exec "$CONTAINER" tmux has-session -t =work
	[ "$status" -ne 0 ]
}

@test "run hands the request to the agent as one argument, in the workdir" {
	run --separate-stderr "$LABHOST" run echo-agent two words "and it's"
	[ "$status" -eq 0 ]
	[ "$output" = "/workspace
|-p|
|two words and it's|" ]
}

@test "run returns the agent's own exit code" {
	run "$LABHOST" run exit-agent 7
	[ "$status" -eq 7 ]
}

@test "a stopped container exits 3, a missing one too" {
	LAB_CONTAINER=$CONTAINER-stopped run --separate-stderr "$LABHOST" ls
	[ "$status" -eq 3 ]
	[[ "$stderr" == *"is not running: docker start $CONTAINER-stopped"* ]]

	LAB_CONTAINER=crux-e2e-nosuch run --separate-stderr "$LABHOST" ls
	[ "$status" -eq 3 ]
	[[ "$stderr" == *"no container named 'crux-e2e-nosuch'"* ]]
}

@test "an unreachable daemon exits 4" {
	DOCKER_HOST=unix:///nonexistent/docker.sock run --separate-stderr "$LABHOST" ls
	[ "$status" -eq 4 ]
	[[ "$stderr" == *"docker daemon is unreachable"* ]]
}

@test "the layers report one version, and lab doctor passes in the container" {
	v=$(cat "$ROOT/VERSION")
	run "$LABHOST" --version
	[ "$output" = "lab-host $v" ]
	run "$LABHOST" -- --version
	[ "$output" = "lab $v" ]
	run "$LABHOST" -- doctor
	[ "$status" -eq 0 ]
	[[ "$output" == *"ok    agent: echo-agent"* ]]
}

@test "the tmux bindings from the mounted directory are loaded" {
	make_session work
	run docker exec "$CONTAINER" tmux list-keys -T prefix U
	[[ "$output" == *"lab up"* ]]
}

@test "cx run: quoting survives the remote shell, lab-host and docker exec" {
	need_tool fish
	run env PATH="$CX_PATH" CX_HOST=e2e fish --no-config \
		--command "source '$ROOT/fish/cx.fish'; cx run echo-agent \"it's\" '\$HOME' '=x' '*'" </dev/null
	[ "$status" -eq 0 ]
	[ "$output" = "/workspace
|-p|
|it's \$HOME =x *|" ]
}

@test "cx doctor walks the real chain and passes" {
	need_tool fish
	run env PATH="$CX_PATH" CX_HOST=e2e CX_TRANSPORT=ssh fish --no-config \
		--command "source '$ROOT/fish/cx.fish'; cx doctor" </dev/null
	[ "$status" -eq 0 ]
	[[ "$output" == *"ok    lab-host $(cat "$ROOT/VERSION")"* ]]
	[[ "$output" == *"ok    lab $(cat "$ROOT/VERSION")"* ]]
	[[ "$output" != *FAIL* ]]
}
