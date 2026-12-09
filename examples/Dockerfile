# Agent container: tmux + coding agents + the toolchains the agents build with.
# Works on arm64 and amd64. Build with: docker build -t crux-agents examples/
FROM node:24-bookworm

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

# Rust: system-wide, so every user gets the same toolchain.
ENV RUSTUP_HOME=/usr/local/rustup CARGO_HOME=/usr/local/cargo PATH=/usr/local/cargo/bin:$PATH
RUN curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path \
 && rustup component add rustfmt clippy rust-analyzer \
 && chmod -R a+rX /usr/local/rustup /usr/local/cargo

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
 && npm cache clean --force

# `lab` and /etc/tmux.conf are bind-mounted from the repo, see compose.yaml.
USER node
WORKDIR /workspace
CMD ["sleep", "infinity"]
