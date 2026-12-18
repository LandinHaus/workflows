# node:24.24.0-bookworm-slim (multi-arch digest), matching the Node.js 24 that CI runs. Its user node (uid 1000)
# runs the commands.
FROM mirror.gcr.io/library/node:24.24.0-bookworm-slim@sha256:115c0283a4266dd3efe6c0cd3841738842d8fd66fb8b4fd2eebbaee2ff7d27b8

# Exact Debian versions stop resolving after the next bookworm security release; bump them when the build fails.
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    ca-certificates=20250419~deb12u2 \
    curl=7.88.1-10+deb12u15 \
    git=1:2.39.5-0+deb12u3 \
    python3=3.11.2-1+b1 \
  && rm -rf /var/lib/apt/lists/*

# Exact version of zizmor, the one lint tool CI runs (gates.yml), verified by SHA-256 checksum.
# jq 1.7.1 matches ubuntu-latest (Debian bookworm ships jq 1.6, which rejects `--arg label`).
ARG ZIZMOR_VERSION=1.33.1
ARG JQ_VERSION=1.7.1

RUN set -eu; \
  arch=$(dpkg --print-architecture); \
  case "$arch" in \
    amd64) \
      zizmor_target=x86_64-unknown-linux-gnu; \
      zizmor_sha=3e6a301c7a820a2501915f5a9de8c0486da82bdec7965f068477538a98743d43; \
      jq_sha=5942c9b0934e510ee61eb3e30273f1b3fe2590df93933a93d7c58b81d19c8ff5; \
      ;; \
    arm64) \
      zizmor_target=aarch64-unknown-linux-gnu; \
      zizmor_sha=aa487c792a7cbbe86e4f8dccd3b66de33b3b51813c090aaa0842d7ea08a3fc35; \
      jq_sha=4dd2d8a0661df0b22f1bb9a1f9830f06b6f3b8f7d91211a1ef5d7c4f06a8b4a5; \
      ;; \
    *) echo "unsupported architecture: $arch" >&2; exit 1 ;; \
  esac; \
  tmp=$(mktemp -d); \
  trap 'rm -rf "$tmp"' EXIT; \
  curl -fsSL "https://github.com/zizmorcore/zizmor/releases/download/v${ZIZMOR_VERSION}/zizmor-${zizmor_target}.tar.gz" \
    -o "$tmp/zizmor.tar.gz"; \
  printf '%s  %s\n' "$zizmor_sha" "$tmp/zizmor.tar.gz" | sha256sum -c -; \
  tar -xzf "$tmp/zizmor.tar.gz" -C /usr/local/bin zizmor; \
  curl -fsSL "https://github.com/jqlang/jq/releases/download/jq-${JQ_VERSION}/jq-linux-${arch}" \
    -o /usr/local/bin/jq; \
  printf '%s  %s\n' "$jq_sha" /usr/local/bin/jq | sha256sum -c -; \
  chmod 0755 /usr/local/bin/zizmor /usr/local/bin/jq

USER node
