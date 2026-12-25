# Claude Code + kubectl + flux, for running `claude remote-control` in cobbler.
#
# CI (.github/workflows/build.yml) builds it for amd64 and arm64 and pushes
# ghcr.io/joshgordon/claude-code-pod:<Claude Code version>. Local build:
#   podman build -t ghcr.io/joshgordon/claude-code-pod:dev .
#
# Claude Code updates itself by default. Here it can't (read-only root
# filesystem, DISABLE_UPDATES in the pod), so a new version means a new image.
FROM docker.io/library/node:24-bookworm-slim

# Set by buildx/podman for the platform being built.
ARG TARGETARCH
# renovate: datasource=npm depName=@anthropic-ai/claude-code
ARG CLAUDE_CODE_VERSION=2.1.358
# Keep within one minor version of the cluster (cobbler runs 1.36).
ARG KUBECTL_VERSION=v1.36.8
# renovate: datasource=github-releases depName=fluxcd/flux2
ARG FLUX_VERSION=2.10.2

# Everyday tools for poking at a cluster. tini reaps the processes that
# Claude's Bash tool leaves behind; python3 runs the entrypoint.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash ca-certificates curl dnsutils git jq less procps python3 ripgrep tini \
 && rm -rf /var/lib/apt/lists/*

RUN curl -fsSLo /usr/local/bin/kubectl \
      "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${TARGETARCH}/kubectl" \
 && echo "$(curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${TARGETARCH}/kubectl.sha256")  /usr/local/bin/kubectl" \
      | sha256sum -c - \
 && chmod 0755 /usr/local/bin/kubectl

RUN cd /tmp \
 && f="flux_${FLUX_VERSION}_linux_${TARGETARCH}.tar.gz" \
 && curl -fsSLO "https://github.com/fluxcd/flux2/releases/download/v${FLUX_VERSION}/${f}" \
 && curl -fsSL "https://github.com/fluxcd/flux2/releases/download/v${FLUX_VERSION}/flux_${FLUX_VERSION}_checksums.txt" \
      | grep " ${f}\$" | sha256sum -c - \
 && tar -xzf "${f}" -C /usr/local/bin flux \
 && rm "${f}"

# The npm package pulls in the same native binary as the standalone
# installer; node isn't used at runtime.
RUN npm install -g "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
 && npm cache clean --force \
 && claude --version

COPY entrypoint.py /usr/local/lib/claude-pod/entrypoint.py

# The image's `node` user (uid 1000). Its home is a PVC in the pod.
USER 1000:1000
WORKDIR /home/node
# Arguments (the pod's `args`) go on to `claude remote-control`.
ENTRYPOINT ["/usr/bin/tini", "--", "python3", "/usr/local/lib/claude-pod/entrypoint.py"]
CMD ["--name", "claude-code-pod", "--spawn", "same-dir"]
