# Agent container: tmux + coding agents + the toolchains the agents build with.
# Works on arm64 and amd64. Build with: docker build -t crux-agents examples/
FROM node:24-bookworm

# update.sh prunes superseded images by this label, so it never touches other projects'
LABEL org.crux-bastion.image=agents

ARG GO_VERSION=latest
# Changing REFRESH (update.sh passes the date) invalidates the layers below, so a rebuild
# fetches the newest Go, Rust and agents instead of reusing cached ones.
ARG REFRESH=0

USER root

RUN printf 'Acquire::Retries "5";\nAcquire::http::Timeout "30";\nAcquire::https::Timeout "30";\n' > /etc/apt/apt.conf.d/80-network \
 && printf 'retry = 5\nretry-all-errors\nconnect-timeout = 20\nspeed-time = 30\nspeed-limit = 10000\n' > /root/.curlrc \
 && apt-get update \
 && apt-get install -y --no-install-recommends tmux jq ripgrep fd-find sqlite3 \
 && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
      -o /usr/share/keyrings/githubcli-archive-keyring.gpg \
 && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
      > /etc/apt/sources.list.d/github-cli.list \
 && apt-get update && apt-get install -y --no-install-recommends gh \
 && ln -s "$(command -v fdfind)" /usr/local/bin/fd \
 && rm -rf /var/lib/apt/lists/*

# Go: the tarball, not apt — Debian's golang is years behind.
RUN set -eu; echo "refresh ${REFRESH}"; \
    v="${GO_VERSION}"; \
    if [ "$v" = latest ]; then v="$(curl -fsSL "https://go.dev/VERSION?m=text" | head -1)"; fi; \
    curl -fsSL "https://go.dev/dl/go${v#go}.linux-$(dpkg --print-architecture).tar.gz" | tar -C /usr/local -xz; \
    ln -s /usr/local/go/bin/go /usr/local/go/bin/gofmt /usr/local/bin/

# Rust: system-wide, so every user gets the same toolchain. Owned by node, the user the
# agents run as: cargo writes its registry and git caches into CARGO_HOME, so a
# read-only one breaks `cargo build` at the first dependency, and rustup needs RUSTUP_HOME
# to add a target or a component.
ENV RUSTUP_HOME=/usr/local/rustup CARGO_HOME=/usr/local/cargo PATH=/usr/local/cargo/bin:$PATH
RUN curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path \
 && rustup component add rustfmt clippy rust-analyzer \
 && chown -R node:node /usr/local/rustup /usr/local/cargo

# uv for Python projects; trz/tsz for `lab up` file transfer.
RUN curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR=/usr/local/bin sh \
 && GOBIN=/usr/local/bin go install github.com/trzsz/trzsz-go/cmd/trz@latest \
 && GOBIN=/usr/local/bin go install github.com/trzsz/trzsz-go/cmd/tsz@latest \
 && go clean -cache -modcache

# Agents. Native binaries come from per-platform optional packages: never pass
# --omit=optional or --ignore-scripts here, or `claude` ends up as a stub that fails
# with "exec format error".
RUN npm install -g \
      @anthropic-ai/claude-code \
      @openai/codex \
      @github/copilot \
      @google/gemini-cli \
      @qwen-code/qwen-code \
 && npm cache clean --force \
 && chown -R node:node /usr/local/lib/node_modules \
 && chown node:node /usr/local/bin

# The global npm tree belongs to node (and so does /usr/local/bin itself, where npm keeps
# the command links, not the files in it): agents that update themselves can do it as the
# user they run as. A self-update lasts until the next rebuild, update.sh brings fresh ones.

# `lab` and the tmux bindings come from the repo, bind-mounted as directories (see
# compose.yaml): /opt/crux/bin and /opt/crux/tmux. Directories, not single files: `git pull`
# on the host replaces a file with a new one, and a mount of the old file would keep
# showing the old contents until the container restarts — which ends every session.
# A directory mount follows the new file at once.
RUN ln -s /opt/crux/bin/lab /usr/local/bin/lab \
 && printf 'source-file -q /opt/crux/tmux/lab.tmux.conf\n' >/etc/tmux.conf

USER node
WORKDIR /workspace
CMD ["sleep", "infinity"]
