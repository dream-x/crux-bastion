# Changelog

Versions follow [semver](https://semver.org). `cx`, `lab-host` and `lab` carry the same
number (see `VERSION`); `cx doctor` warns when the three drift apart. A release is a
`vX.Y.Z` tag: CI checks it against `VERSION`, publishes the notes below as a GitHub
release and tags the image `X.Y.Z`.

## 0.3.0

- `cx doctor`: checks the whole chain — local transport, ssh login, `lab-host` and
  `mosh-server`/`tsshd` on the host, the container, versions of all three layers, and
  `lab doctor` inside the container (tmux, workdir, agents, trzsz).
- `--version` on `cx`, `lab-host` and `lab`; `lab agents` lists the agent presets.
- fish completions for `cx`: subcommands, agents, live session names.
- `install.sh`: `client` links `cx` and its completions, `host <ssh-host>` clones the
  repository on the host, links `lab-host`, optionally starts the container.
- The example container mounts `bin/` and `tmux/` as directories: a `git pull` on the
  host reaches the running container without a restart.
- `lab-host` suggests `systemctl start docker` on a systemd host instead of `colima start`.
- CI: an end-to-end job drives a real container through `lab-host` and `cx`; the image
  smoke test checks the one-shot flags of every agent; actions pinned by commit, kept
  current by Dependabot; the image gets SBOM and provenance attestations and a
  vulnerability scan; releases from tags.

## 0.2.0

- Review fixes: `lab run codex` uses `codex exec`; `lab up` never types a file name with
  control characters; the example image is writable by its user; mosh keeps lab-host's
  errors on screen; `lab kill` takes hand-made session names.
- CI: tests on Linux and macOS; the agent image for `linux/arm64` and `linux/amd64` on
  `ghcr.io/dream-x/crux-bastion/agents`, rebuilt weekly.

## 0.1.0

- `cx`, `lab-host`, `lab`: persistent agent sessions in a container over mosh, tssh or ssh.
- File transfer over trzsz: `lab up`, tmux popups.
- An example agent image: Dockerfile, compose and update script.
