# Completions for cx. Installed as ~/.config/fish/completions/cx.fish (a symlink, like the
# function itself: `install.sh client` makes both).
#
# Session and agent names live on the bastion, so completing them costs one ssh round
# trip. It runs with BatchMode and a short timeout: a host that is down or asks for a
# password yields no candidates instead of a hung prompt. With ssh connection sharing
# (ControlMaster in ~/.ssh/config) the round trip is close to free.

function __cx_complete_lab --description 'ask lab on the bastion, quietly'
    set -l cx_host bastion
    test -n "$CX_HOST"; and set cx_host $CX_HOST
    ssh -o BatchMode=yes -o ConnectTimeout=3 $cx_host lab-host -- $argv </dev/null 2>/dev/null
end

function __cx_complete_sessions --description 'live session names'
    # `lab ls` prints "name: N windows"; tmux never allows `:` in a name
    __cx_complete_lab ls | string replace -r ': .*' ''
end

# true while the word being completed is the second one: `cx attach <here>`
function __cx_complete_second_word
    test (count (commandline -opc)) -eq 2
end

complete -c cx -f

complete -c cx -n __fish_use_subcommand -a attach -d 'attach or create a session'
complete -c cx -n __fish_use_subcommand -a run -d 'one-shot request to an agent'
complete -c cx -n __fish_use_subcommand -a ls -d 'list sessions'
complete -c cx -n __fish_use_subcommand -a kill -d 'kill a session'
complete -c cx -n __fish_use_subcommand -a doctor -d 'check transport, host, container'
complete -c cx -n __fish_use_subcommand -a '(__cx_complete_lab agents)' -d 'agent session'
complete -c cx -n __fish_use_subcommand -s h -l help -d 'help'
complete -c cx -n __fish_use_subcommand -s V -l version -d 'version'

complete -c cx -n '__fish_seen_subcommand_from attach kill; and __cx_complete_second_word' \
    -a '(__cx_complete_sessions)' -d session
complete -c cx -n '__fish_seen_subcommand_from run; and __cx_complete_second_word' \
    -a '(__cx_complete_lab agents)' -d agent
