# A small stand-in for the agent image, for the end-to-end tests: the same layout the real
# one has (lab and the tmux bindings mounted as directories, user node, uid 1000), but
# with tmux and two fake agents instead of a few gigabytes of toolchains.
FROM debian:bookworm-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends tmux \
 && rm -rf /var/lib/apt/lists/* \
 && useradd -m -u 1000 node \
 && mkdir -p /workspace /exchange \
 && chown node:node /workspace /exchange \
 && ln -s /opt/crux/bin/lab /usr/local/bin/lab \
 && printf 'source-file -q /opt/crux/tmux/lab.tmux.conf\n' >/etc/tmux.conf
# echo-agent prints every argument on a line of its own, between bars, and its working
# directory; exit-agent exits with the code given as its request
COPY --chmod=0755 <<'AGENT' /usr/local/bin/echo-agent
#!/bin/sh
pwd
for a in "$@"; do printf '|%s|\n' "$a"; done
AGENT
COPY --chmod=0755 <<'AGENT' /usr/local/bin/exit-agent
#!/bin/sh
eval "last=\${$#}"
exit "$last"
AGENT
USER node
WORKDIR /workspace
CMD ["sleep", "infinity"]
