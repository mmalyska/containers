# apt provides the OS and mise.toml lists every tool. Nothing goes under
# /home/vscode: the workspace mounts a volume over the home directory.
FROM ubuntu:26.04@sha256:a8417def3fc37c2d8cf513fe69ef871d415a45a27847779fae461c5047710edd
ARG VERSION
ARG CHANNEL
# renovate: datasource=github-releases depName=jdx/mise
ARG MISE_VERSION=v2026.12.21
# The commit that agent-ntfy, its hooks, the agent rules, review-watch, merge-gate, merge-pr, merge-watch, merge-report, renovate-merge and the Paseo plugin are taken from.
# renovate: datasource=git-refs depName=https://github.com/mmalyska/agent-platform
ARG AGENT_PLATFORM_SHA=fccfa897e27c3a5a6e492c5f2c9c4d0499241cca

LABEL devcontainer.metadata='[{"remoteUser":"vscode","containerUser":"vscode","mounts":["source=dev-workstation-cache,target=/cache,type=volume"]}]'

# /opt/mise is not writable by vscode, so Claude Code could not update itself.
# mise reads image tools from there and installs new ones into the home volume.
ENV MISE_SHARED_INSTALL_DIRS=/opt/mise/installs DISABLE_AUTOUPDATER=1

# By default mise's Go support sets GOBIN to the bin directory of the Go install, which is in
# the read-only /opt/mise, so `go install` fails. Off, Go uses its own default, $HOME/go/bin.
ENV MISE_GO_SET_GOBIN=false

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      bash-completion \
      bind9-dnsutils \
      ca-certificates \
      curl \
      fd-find \
      gettext-base \
      git \
      ipcalc \
      libatomic1 \
      locales \
      nano \
      openssh-client \
      openssh-server \
      ripgrep \
      tzdata \
      unzip \
      vim \
    && rm -f /etc/ssh/ssh_host_* \
    && locale-gen en_US.UTF-8 \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

ENV LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8

COPY apps/dev-workstation/mise.toml /etc/mise/config.toml

# The Claude Agent SDK that Paseo depends on brings its own Claude Code binaries (about 370 MB each).
# Paseo only starts the `claude` it finds on PATH, so they are removed in the layer that installs them.
RUN case "$(dpkg --print-architecture)" in amd64) arch=x64 ;; arm64) arch=arm64 ;; esac \
    && asset="mise-${MISE_VERSION}-linux-${arch}" base="https://github.com/jdx/mise/releases/download/${MISE_VERSION}" \
    && curl -fsSL --retry 5 "$base/$asset" -o /usr/local/bin/mise \
    && echo "$(curl -fsSL --retry 5 "$base/SHASUMS256.txt" | grep "$asset\$" | cut -d' ' -f1)  /usr/local/bin/mise" | sha256sum --check --quiet \
    && chmod 755 /usr/local/bin/mise \
    && MISE_DATA_DIR=/opt/mise mise install --yes \
    && find /opt/mise/installs -type f -name claude -path '*/claude-agent-sdk-linux-*' -delete \
    && rm -rf /opt/mise/downloads /root/.cache /root/.local

# Root-owned, so an agent cannot change the plugin its daemon runs, nor the rules it follows. Fetching by commit makes git verify the content.
# Hooks in these two system paths add to the user's own, and Codex runs them without asking for trust.
RUN git init --quiet /tmp/agent-platform \
    && cd /tmp/agent-platform \
    && git fetch --quiet --depth 1 https://github.com/mmalyska/agent-platform "${AGENT_PLATFORM_SHA}" \
    && git checkout --quiet FETCH_HEAD \
    && install -D -m 755 scripts/agent-ntfy /usr/local/bin/agent-ntfy \
    && install -D -m 644 scripts/hooks/claude-code.json /etc/claude-code/managed-settings.d/agent-ntfy.json \
    && install -D -m 644 scripts/hooks/codex.json /etc/codex/hooks.json \
    && install -D -m 755 scripts/review-watch /usr/local/bin/review-watch \
    && install -D -m 755 scripts/merge-gate /usr/local/bin/merge-gate \
    && install -D -m 755 scripts/merge-pr /usr/local/bin/merge-pr \
    && install -D -m 755 scripts/merge-watch /usr/local/bin/merge-watch \
    && install -D -m 755 scripts/merge-report /usr/local/bin/merge-report \
    && install -D -m 755 scripts/renovate-merge /usr/local/bin/renovate-merge \
    && install -d -m 755 /opt/agent-rules \
    && install -m 644 agent-rules/*.md /opt/agent-rules/ \
    && mkdir /opt/paseo-plugins \
    && cp -r plugins/platform-resume /opt/paseo-plugins/ \
    && rm -rf /tmp/agent-platform

# Set after the install, which would otherwise leave its downloads in the image. Rebuildable
# caches stay off the backed-up volumes. Only /cache itself can be relied on: a mount there
# starts empty, and Terraform fails if its plugin cache directory is missing.
ENV XDG_CACHE_HOME=/cache GOMODCACHE=/cache/go/mod npm_config_cache=/cache/npm TF_PLUGIN_CACHE_DIR=/cache UV_LINK_MODE=copy

# Symlinks instead of PATH entries: /etc/profile resets PATH in login shells.
# /etc/skel is the seed for an empty home volume, so it must be final before useradd.
# The base image gives UID 1000 to a default ubuntu user.
RUN ln -s /opt/mise/shims/* /usr/local/bin/ \
    && ln -s /usr/bin/fdfind /usr/local/bin/fd \
    && printf '%s\n' 'eval "$(mise activate bash)"' 'eval "$(direnv hook bash)"' >> /etc/bash.bashrc \
    && git config --system init.defaultBranch main \
    && git config --system pull.rebase true \
    && userdel --remove ubuntu \
    && useradd --create-home --uid 1000 --shell /bin/bash vscode \
    && mkdir /workspaces /cache \
    && chown vscode:vscode /workspaces /cache

# Numeric, so a pod with runAsNonRoot can verify it.
USER 1000:1000
WORKDIR /workspaces
