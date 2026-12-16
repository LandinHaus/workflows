# node:24.24.0-bookworm-slim (multi-arch digest), matching the Node.js 24 that CI runs. Its user node (uid 1000)
# runs the commands.
FROM docker.io/library/node:24.24.0-bookworm-slim@sha256:115c0283a4266dd3efe6c0cd3841738842d8fd66fb8b4fd2eebbaee2ff7d27b8

# Exact Debian versions stop resolving after the next bookworm security release; bump them when the build fails.
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    ca-certificates=20250419~deb12u2 \
    curl=7.88.1-10+deb12u15 \
    git=1:2.39.5-0+deb12u3 \
    python3=3.11.2-1+b1 \
    xz-utils=5.4.1-1+deb12u2 \
  && rm -rf /var/lib/apt/lists/*

# Exact versions of the lint and text tools that CI runs (gates.yml and ci.yml), verified by SHA-256 checksum.
# ShellCheck 0.11.0 matches the version bundled inside docker.io/rhysd/actionlint:1.7.12.
# jq 1.7.1 matches ubuntu-latest (Debian bookworm ships jq 1.6, which rejects `--arg label`).
ARG ACTIONLINT_VERSION=1.7.12
ARG SHELLCHECK_VERSION=0.11.0
ARG ZIZMOR_VERSION=1.33.1
ARG TYPOS_VERSION=1.53.0
ARG JQ_VERSION=1.7.1

RUN set -eu; \
  arch=$(dpkg --print-architecture); \
  case "$arch" in \
    amd64) \
      actionlint_arch=amd64; \
      actionlint_sha=8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8; \
      shellcheck_arch=x86_64; \
      shellcheck_sha=8c3be12b05d5c177a04c29e3c78ce89ac86f1595681cab149b65b97c4e227198; \
      zizmor_target=x86_64-unknown-linux-gnu; \
      zizmor_sha=3e6a301c7a820a2501915f5a9de8c0486da82bdec7965f068477538a98743d43; \
      typos_target=x86_64-unknown-linux-musl; \
      typos_sha=e9f7ad767336661a22b4977e929bdb8fef3d3d1ddb630e0cace651058e762681; \
      jq_sha=5942c9b0934e510ee61eb3e30273f1b3fe2590df93933a93d7c58b81d19c8ff5; \
      ;; \
    arm64) \
      actionlint_arch=arm64; \
      actionlint_sha=325e971b6ba9bfa504672e29be93c24981eeb1c07576d730e9f7c8805afff0c6; \
      shellcheck_arch=aarch64; \
      shellcheck_sha=12b331c1d2db6b9eb13cfca64306b1b157a86eb69db83023e261eaa7e7c14588; \
      zizmor_target=aarch64-unknown-linux-gnu; \
      zizmor_sha=aa487c792a7cbbe86e4f8dccd3b66de33b3b51813c090aaa0842d7ea08a3fc35; \
      typos_target=aarch64-unknown-linux-musl; \
      typos_sha=836dc050ba38f728ec8ed35ecb6d47d2959a8a6a9f22003c2dac0e08e605f7e6; \
      jq_sha=4dd2d8a0661df0b22f1bb9a1f9830f06b6f3b8f7d91211a1ef5d7c4f06a8b4a5; \
      ;; \
    *) echo "unsupported architecture: $arch" >&2; exit 1 ;; \
  esac; \
  tmp=$(mktemp -d); \
  trap 'rm -rf "$tmp"' EXIT; \
  curl -fsSL "https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VERSION}/actionlint_${ACTIONLINT_VERSION}_linux_${actionlint_arch}.tar.gz" \
    -o "$tmp/actionlint.tar.gz"; \
  printf '%s  %s\n' "$actionlint_sha" "$tmp/actionlint.tar.gz" | sha256sum -c -; \
  tar -xzf "$tmp/actionlint.tar.gz" -C /usr/local/bin actionlint; \
  curl -fsSL "https://github.com/koalaman/shellcheck/releases/download/v${SHELLCHECK_VERSION}/shellcheck-v${SHELLCHECK_VERSION}.linux.${shellcheck_arch}.tar.xz" \
    -o "$tmp/shellcheck.tar.xz"; \
  printf '%s  %s\n' "$shellcheck_sha" "$tmp/shellcheck.tar.xz" | sha256sum -c -; \
  tar -xJf "$tmp/shellcheck.tar.xz" -C "$tmp" "shellcheck-v${SHELLCHECK_VERSION}/shellcheck"; \
  mv "$tmp/shellcheck-v${SHELLCHECK_VERSION}/shellcheck" /usr/local/bin/shellcheck; \
  curl -fsSL "https://github.com/zizmorcore/zizmor/releases/download/v${ZIZMOR_VERSION}/zizmor-${zizmor_target}.tar.gz" \
    -o "$tmp/zizmor.tar.gz"; \
  printf '%s  %s\n' "$zizmor_sha" "$tmp/zizmor.tar.gz" | sha256sum -c -; \
  tar -xzf "$tmp/zizmor.tar.gz" -C /usr/local/bin zizmor; \
  curl -fsSL "https://github.com/crate-ci/typos/releases/download/v${TYPOS_VERSION}/typos-v${TYPOS_VERSION}-${typos_target}.tar.gz" \
    -o "$tmp/typos.tar.gz"; \
  printf '%s  %s\n' "$typos_sha" "$tmp/typos.tar.gz" | sha256sum -c -; \
  tar -xzf "$tmp/typos.tar.gz" -C /usr/local/bin ./typos; \
  curl -fsSL "https://github.com/jqlang/jq/releases/download/jq-${JQ_VERSION}/jq-linux-${arch}" \
    -o /usr/local/bin/jq; \
  printf '%s  %s\n' "$jq_sha" /usr/local/bin/jq | sha256sum -c -; \
  chmod 0755 /usr/local/bin/actionlint /usr/local/bin/shellcheck /usr/local/bin/zizmor /usr/local/bin/typos /usr/local/bin/jq

USER node
