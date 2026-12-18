# Start a coding task on an iPad and finish it on a laptop

Say you have ten minutes on the train. You want Codex to trace a failing test,
then review its findings at your desk. Connect to the bastion host from the iPad
and run `lab-host` there. The laptop can join the same tmux session through `cx`.

## Connect once

Start with a [running bastion](../README.md#install). The iPad only needs a
terminal client. This example uses Prompt 3 with Mosh. SSH works too.

1. Generate a dedicated SSH key in Prompt. Add its **public** key to the host
   account's `~/.ssh/authorized_keys`. Keep the private key on the iPad.
2. Create a connection to the Docker **host** using its LAN or VPN address,
   your SSH username, the SSH port (usually 22) and the iPad key. Verify the
   host key fingerprint against a trusted copy on first connection.
3. For Mosh, install `mosh-server` on the host. If Prompt needs a custom
   server path, use the result of `command -v mosh-server` on that host.
   Mosh starts over SSH and then needs UDP (by default 60000–61000) over
   the same network. If the VPN only carries SSH, choose SSH in Prompt.
4. Open the connection and run `lab-host ls`. An empty list is fine.
   If the shell cannot find the command, try `~/bin/lab-host ls`.

## Try the handoff without an agent account

In Prompt, run this at the host prompt:

```sh
lab-host attach ipad-demo
```

You now have a shell inside the container. Set a marker in that shell:

```sh
export HANDOFF=from-ipad
```

Press **Ctrl+B**, release both keys, then press lowercase **d**. This detaches
tmux. Leave the shell running. On a laptop with `cx` configured for the same
host, run `cx attach ipad-demo`. Alternatively, reconnect in Prompt and run
`lab-host attach ipad-demo` again. Inside the shell, check the marker:

```console
$ echo "$HANDOFF"
from-ipad
```

The marker lives only in that shell. Seeing it confirms you resumed the same
process. Type `exit` to end this disposable demo session.

## Dictate a real task

Suppose your checkout is in `examples/projects/my-app` on the host. The
[example stack](compose.yaml) mounts it at `/workspace/my-app`. Replace
`my-app` with your directory name. In Prompt, run `lab-host attach review`.
Once the container shell appears, run:

```sh
cd /workspace/my-app && codex
```

Complete the agent's sign-in if prompted. Wait for the agent's input field,
then use [iPad dictation in Prompt](https://help.panic.com/prompt/prompt-keyboard/).
Review the transcription before pressing Return. For example:

> Find the smallest test that reproduces the failure I paste next. Wait for
> the error output, then trace it to the code. Give me the file, the line
> and a suggested fix. Leave the files unchanged.

Paste the failure, then detach with **Ctrl+B**, **d**. At your desk, use
`cx attach review` to read the answer and continue. The session name is
`review` even though Codex is running in it.

| Goal | In Prompt on the host | On the laptop |
|---|---|---|
| List sessions | `lab-host ls` | `cx ls` |
| Pick a session by number | `lab-host` | `cx` |
| Resume the project above | `lab-host attach review` | `cx attach review` |
| Open the default Codex session | `lab-host codex` | `cx codex` |
| Open the default Copilot session | `lab-host copilot` | `cx copilot` |

If the connection drops, reconnect and check `lab-host ls` first. A typo in
the session name creates a new shell. Both devices use the same checkout on
the host. A separate clone on your laptop needs its own Git sync. Restarting
the container or the host ends the live sessions.
