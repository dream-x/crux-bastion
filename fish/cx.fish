# cx — the bastion client on the local machine: a short command leading to the agent
# sessions on the bastion host.
#
# Three layers: cx (here) → lab-host (on the bastion host) → lab (in the container). cx
# does not parse the command grammar: the arguments go into lab-host as they are. The only
# thing it knows about that grammar is which commands are one-shot (the `$__cx_oneshot`
# list below), and it is exactly cx that is obliged to know it: the transport is chosen at
# this end, before any connection to the bastion host at all. The list is a single one for
# the file — both the transport choice and the line in the help derive from it.
#
# It is installed as a symlink from the repository into ~/.config/fish/functions/cx.fish,
# so the file name must match the function name — otherwise fish's autoloading will not
# find it.
#
# The exit codes are the ones the remote lab-host returned (1 — a tmux error, 2 — bad
# arguments, 3 — the container is not running, 4 — docker is unavailable). `cx run` has
# someone else's code: lab hands the process over to the agent, and the agent's code
# arrives, including 3 and 4 — trouble in the bastion is told apart from them by a
# "lab-host: …" or "lab: …" line on stderr. The second caveat: mosh does not propagate the
# remote command's code at all, so a meaningful exit code exists only in the ssh branches —
# for one-shot commands and for calls without a terminal. Only sessions go over mosh (`cx`,
# `cx attach`, `cx <agent>`), and they have no need for an exit code. A leading `--`
# does not affect that division: the transport is chosen by the first word after it.
#
# CX_HOST — the ssh alias of the bastion host (bastion by default, defined in ~/.ssh/config).
# CX_TRANSPORT — what carries sessions: mosh (the default), tssh or ssh. tssh is the
# trzsz-ssh client in UDP mode (`tssh --udp`, tsshd on the host): it survives roaming and
# sleep the way mosh does, and unlike mosh it passes the terminal stream through intact,
# so trz / tsz work inside the sessions. One-shot commands go over ssh whatever is set.

# One-shot commands: they print a line or two and are done, so they go over ssh rather than
# through mosh. The list is a single one for the file: both the transport choice and the
# line in the help derive from it. `-h` is in it for completeness — a bare `cx -h` is
# intercepted locally and never reaches the transport, but `cx -- -h` travels off for lab's
# own help, and that one is one-shot too. The same goes for `--version` and `-V`, and
# `agents` and `doctor` print a report: all of them are meaningless through mosh.
set -g __cx_oneshot run ls kill agents doctor --help -h --version -V

# the version of the bastion scripts, the same number in cx, lab-host and lab (see lab);
# `cx doctor` compares the three
set -g __cx_version 0.3.0

function __cx_usage --description 'cx help'
    # the list of one-shot commands is substituted rather than retyped: a copy would drift
    # apart from the transport check exactly when a new subcommand is added to lab
    # `--` is mandatory: the list contains `--help`, and without it `string join` would read
    # that as an option of its own and would fail right inside the help
    set -l cx_oneshot_list (string join -- ', ' $__cx_oneshot)
    echo "cx — agent sessions on the bastion host (bastion client)

usage:
  cx                       session menu on the bastion host, pick by number
  cx ls                    list sessions
  cx attach <name>         attach or create a session
  cx <agent>               attach or create a session running that agent
                           (the agents are LAB_AGENTS in the container, see cx -- --help)
  cx run <agent> <text>    one-shot request, no tmux, clean stdout
  cx kill <name>           kill a session
  cx doctor                check the whole chain: transport, host, container
  cx -- --help             help of lab itself, from inside the container
  cx --version             the version of cx
  cx --help                this help

transport: sessions go over mosh (or tssh, see CX_TRANSPORT) when both ends
           have a terminal, ssh otherwise;
           one-shot commands always go over ssh, so their exit code survives
           ($cx_oneshot_list); a leading -- does not change
           that (cx -- kill x is still one-shot)
environment: CX_HOST picks the ssh alias (default: bastion)
             CX_TRANSPORT picks what carries sessions: mosh (default), tssh, ssh;
             tssh --udp keeps trzsz working: prefix+U uploads, prefix+D downloads"
end

# One line of the doctor's report, the same format as `lab doctor` prints, so the two read
# as one list. A failure makes `cx doctor` exit 1.
function __cx_doc --description 'one line of the cx doctor report'
    switch $argv[1]
        case ok
            printf 'ok    %s\n' $argv[2]
        case warn
            printf 'warn  %s\n' $argv[2]
        case fail
            printf 'FAIL  %s\n' $argv[2]
            set -g __cx_doc_failed 1
    end
end

function __cx_doctor --description 'check the chain cx → ssh → lab-host → docker → lab'
    set -l cx_host $argv[1]
    set -l cx_transport $argv[2]
    set -g __cx_doc_failed 0
    # BatchMode: a password prompt would hang a diagnostic; the timeout keeps a dead host
    # from taking the whole TCP timeout to report itself
    set -l cx_ssh ssh -o BatchMode=yes -o ConnectTimeout=10 $cx_host

    echo "== this machine"
    __cx_doc ok "cx $__cx_version, host $cx_host, transport $cx_transport"
    if command -q ssh
        __cx_doc ok "ssh: "(command -s ssh)
    else
        __cx_doc fail "ssh: not installed, nothing can reach the host"
        return 1
    end
    # the transport's client: without it sessions still work, over ssh, but lose roaming
    if test $cx_transport != ssh
        if command -q $cx_transport
            __cx_doc ok "$cx_transport: "(command -s $cx_transport)
        else
            __cx_doc warn "$cx_transport: not installed, sessions fall back to ssh"
        end
    end

    echo "== host $cx_host"
    if not $cx_ssh true </dev/null >/dev/null 2>&1
        __cx_doc fail "ssh $cx_host: cannot log in without a prompt (check ~/.ssh/config, keys)"
        return 1
    end
    __cx_doc ok "ssh $cx_host: logs in"

    # one round trip for every host-side tool; the line is plain POSIX, so zsh runs it too
    set -l cx_probe 'for c in lab-host mosh-server tsshd; do if command -v "$c" >/dev/null 2>&1; then echo "ok $c"; else echo "no $c"; fi; done'
    set -l cx_found ($cx_ssh $cx_probe </dev/null 2>/dev/null)
    if contains -- "ok lab-host" $cx_found
        __cx_doc ok "lab-host: on PATH"
    else
        __cx_doc fail "lab-host: not on PATH for a non-interactive ssh (~/.zshenv?)"
        return 1
    end
    set -l cx_server
    switch $cx_transport
        case mosh
            set cx_server mosh-server
        case tssh
            set cx_server tsshd
    end
    if test -n "$cx_server"
        if contains -- "ok $cx_server" $cx_found
            __cx_doc ok "$cx_server: on PATH"
        else
            __cx_doc warn "$cx_server: not on PATH, $cx_transport cannot start, sessions fall back to ssh"
        end
    end

    # The versions of the three layers: they are installed separately, and a mismatch is
    # the first suspect when something behaves differently from the README.
    # captured first: `string replace` with no arguments would read stdin instead
    set -l cx_lh_version ($cx_ssh (__cx_remote --version | string collect -a) </dev/null 2>/dev/null)
    set cx_lh_version (string replace -r '^lab-host ' '' -- "$cx_lh_version")
    if not string match -qr '^[0-9]' -- "$cx_lh_version"
        __cx_doc warn "lab-host version: unknown (older than 0.3.0?)"
    else if test "$cx_lh_version" = $__cx_version
        __cx_doc ok "lab-host $cx_lh_version"
    else
        __cx_doc warn "lab-host $cx_lh_version, cx $__cx_version: update one of them"
    end

    echo "== container"
    # lab-host reports docker and the container itself, with its own exit codes: 3 and 4
    # are a stopped container and no docker, and its stderr says what to do
    set -l cx_lab_version ($cx_ssh (__cx_remote -- --version | string collect -a) </dev/null 2>&1)
    set -l cx_rc $status
    switch $cx_rc
        case 0
            set cx_lab_version (string replace -r '^lab ' '' -- "$cx_lab_version")
            if test "$cx_lab_version" = $__cx_version
                __cx_doc ok "lab $cx_lab_version"
            else
                __cx_doc warn "lab $cx_lab_version, cx $__cx_version: update one of them"
            end
        case 3 4
            for cx_line in $cx_lab_version
                __cx_doc fail $cx_line
            end
            return 1
        case 2
            __cx_doc warn "lab version: unknown (older than 0.3.0?)"
        case '*'
            __cx_doc fail "lab-host exited $cx_rc: $cx_lab_version"
            return 1
    end
    $cx_ssh (__cx_remote -- doctor | string collect -a) </dev/null 2>&1
    switch $status
        case 0
        case 2
            __cx_doc warn "lab doctor: not available (older than 0.3.0?)"
        case '*'
            set __cx_doc_failed 1
    end

    test $__cx_doc_failed -eq 0
end

function __cx_remote --description 'the command line for the remote shell: lab-host with POSIX quoting'
    # ssh joins its own arguments with spaces and hands them to the remote shell as a single
    # string, so the quoting has to be done here: without it `cx run omp "two words"` would
    # arrive as two arguments. Only what actually requires it is quoted — otherwise the
    # command cannot be read either in `ps` or in the stub's log.
    #
    # The string is assembled by concatenation rather than through `set -a`: the argument
    # `--` (and it does arrive, in `cx -- --help`) would be eaten by the `set` builtin as
    # the end of its own options.
    set -l cx_line lab-host
    for cx_arg in $argv
        if test -z "$cx_arg"
            # an empty argument is an argument too, and it is obliged to arrive empty: the
            # general branch below would turn it into a lone space. The check comes first
            # also because `string match` with no strings would read stdin
            set cx_line "$cx_line ''"
        else if string match -qr -- '\A[A-Za-z0-9_.,:@/+-][A-Za-z0-9_.,:=@/+-]*\z' $cx_arg
            # The anchors are \A and \z specifically, not ^ and $: in PCRE `$` also matches
            # before a final newline, so "foo\n" passed for "no quoting needed" and travelled
            # raw — the remote shell saw a second command right after it.
            #
            # The first character is a class of its own, without `=`: the remote shell we
            # tested against is zsh (its `~/.zshenv` is read by a non-interactive ssh too),
            # and zsh has EQUALS enabled by default — a word starting with `=` is replaced
            # by the path to the command of that name. `attach =ls` arrived as `/bin/ls`,
            # and `run pi =hello` brought the whole line down ("zsh: hello not found")
            # before it ever reached lab-host. Inside a word `=` is harmless: the only thing
            # standing in command position is `lab-host` itself, so `LANG=C` will not turn
            # into an assignment and there is no reason to quote it.
            set cx_line "$cx_line $cx_arg"
        else
            # The classic POSIX substitution: single quotes around it, and a single quote
            # inside turns into '\'' — it survives any characters, a newline included.
            #
            # The argument has to arrive byte for byte, trailing newlines too, and fish's
            # command substitution trims those. So a sentinel `Z` rides at the end through
            # the substitution, protecting them, and is then swapped for the closing quote:
            # at no point does the value end in a newline that could be trimmed.
            set -l cx_quoted (string replace --all -- "'" "'\\''" "$cx_arg"Z | string collect)
            set cx_quoted (string replace -r -- 'Z\z' "'" $cx_quoted | string collect)
            set cx_line "$cx_line '$cx_quoted"
        end
    end
    printf '%s\n' $cx_line
end

function cx --description 'agent sessions on the bastion host: mosh with a fallback to ssh'
    # an empty CX_HOST does not count as set: the same semantics as ${LAB_CONTAINER:-agents}
    # in lab-host, otherwise ssh would get an empty host name and would complain in a way
    # nobody can make sense of
    set -l cx_host bastion
    test -n "$CX_HOST"; and set cx_host $CX_HOST

    switch "$argv[1]"
        case -h --help
            __cx_usage
            return 0
    end

    set -l cx_transport mosh
    test -n "$CX_TRANSPORT"; and set cx_transport $CX_TRANSPORT
    if not contains -- $cx_transport mosh tssh ssh
        echo "cx: unknown CX_TRANSPORT '$cx_transport' (mosh, tssh or ssh)" >&2
        return 2
    end

    # handled here, not on the host: the version is this file's, and the doctor is the
    # one command that must work when the far side does not
    switch "$argv[1]"
        case --version -V
            echo "cx $__cx_version"
            return 0
        case doctor
            if test (count $argv) -gt 1
                echo "cx: doctor takes no arguments" >&2
                return 2
            end
            __cx_doctor $cx_host $cx_transport
            return
    end

    # The decision about the transport is taken on the same command that lab will see —
    # that is, already without the leading `--`. The `--` itself does not go anywhere and
    # travels on (lab-host will strip it, exactly one): without this step everything that
    # goes through the `cx -- ...` loophole bypassed the rule below and went over mosh.
    set -l cx_words $argv
    if test (count $cx_words) -gt 0; and test "$cx_words[1]" = --
        set -e cx_words[1]
    end

    # Only sessions go over mosh: mosh is a terminal emulator, it hands back a painted
    # screen instead of clean stdout and does not propagate the exit code (`cx kill nope`
    # over mosh would return 0 for a session that does not exist). The older one-shot
    # wrappers this replaces could handle pipes and scripts, and the replacement is obliged
    # to handle them too.
    set -l cx_is_oneshot 0
    if contains -- "$cx_words[1]" $__cx_oneshot
        set cx_is_oneshot 1
    end

    # A terminal is needed at both ends: the mosh client will not start without one at all,
    # and lab-host decides by the TTY whether to give `docker exec -it`.
    set -l cx_tty 0
    if isatty stdin; and isatty stdout
        set cx_tty 1
    end

    set -l cx_session 0
    if test $cx_is_oneshot -eq 0; and test $cx_tty -eq 1
        set cx_session 1
    end

    if test $cx_session -eq 1; and test $cx_transport = tssh
        if command -q tssh
            # tssh parses its options anywhere on the line, even after the host name,
            # so the remote command travels as one already-quoted string, the same one
            # ssh gets: as separate words `-c` or `-t` in it would be taken by tssh.
            # tsshd splits that string into words itself (no shell on the far side),
            # following the same POSIX quoting rules.
            tssh --udp -t $cx_host (__cx_remote $argv | string collect -a)
            set -l cx_rc $status
            # Unlike mosh, tssh does pass the remote code through. The codes the far side
            # is known to produce are returned as they are, and a second try over ssh
            # would only print the same error twice: 1-4 are lab-host's own verdicts
            # (tmux error, bad arguments, no container, no docker), 125-127 come from
            # `docker exec` itself (it failed, lab is not executable, lab is not in the
            # container). Anything else is taken for a failure of tssh — no tsshd on the
            # host, the host unreachable — and retried over ssh, which is safe because
            # only idempotent attach-or-create reaches this branch.
            if test $cx_rc -le 4; or contains -- $cx_rc 125 126 127
                return $cx_rc
            end
            echo "cx: tssh exited $cx_rc, falling back to ssh" >&2
        else
            echo "cx: CX_TRANSPORT=tssh but tssh is not installed, using ssh" >&2
        end
    else if test $cx_session -eq 1; and test $cx_transport = mosh; and command -q mosh
        # the arguments go as a list: the mosh wrapper quotes them itself (shell_quote), so
        # a second helping of quotes here would only break things.
        #
        # MOSH_NO_TERM_INIT keeps mosh off the alternate screen. With it on, whatever the
        # remote side printed last is wiped when mosh exits — and that is exactly where
        # lab-host's verdicts land ("container is not running", "bad session name"): mosh
        # carries no exit code, so that line is the only report the user gets. A value
        # the user set on their own is respected.
        set -l cx_no_init 1
        set -q MOSH_NO_TERM_INIT; and set cx_no_init $MOSH_NO_TERM_INIT
        MOSH_NO_TERM_INIT=$cx_no_init mosh $cx_host -- lab-host $argv
        set -l cx_rc $status
        if test $cx_rc -eq 0
            return 0
        end
        # Any non-zero code from mosh is trouble with the transport, not with the remote
        # command: mosh does not propagate the remote command's code and returns 0 on a
        # normal exit as well (including when the user detaches). That is why the fallback
        # does not fire on an ordinary exit from a session, and does fire when the client
        # could not connect.
        #
        # Re-running here is safe precisely because only sessions go over mosh:
        # attach-or-create is idempotent, and a repeat brings you back into the same
        # session. The non-idempotent `kill` never lands in this branch at all (see
        # $__cx_oneshot).
        echo "cx: mosh exited $cx_rc, falling back to ssh" >&2
    end

    set -l cx_remote (__cx_remote $argv | string collect -a)
    if test $cx_tty -eq 1; and test $cx_is_oneshot -eq 0
        ssh $cx_host -t $cx_remote
    else
        ssh $cx_host $cx_remote
    end
end
