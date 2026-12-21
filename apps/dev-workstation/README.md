# dev-workstation

Shared development image for Coder workspaces and devcontainers, published for
`linux/amd64` and `linux/arm64`. It carries the `devcontainer.metadata` label, so a
repository can use it with `"image": ...` and no `features` block. Reference it by digest.

## Tools

`mise.toml` lists every tool and its version, and Renovate bumps them. To add a tool, add a
line there and a check in `ci/goss.yaml`. `apt` in the `Dockerfile` only provides the OS.

Image tools are in `/opt/mise`, read-only, and their shims are linked into `/usr/local/bin`.
A workspace mounts one volume on `/home/vscode` and one on `/workspaces`, the default directory,
so the image installs nothing under either. The volumes must be writable by UID 1000.

Caches for Go, npm, uv, pip, Helm, Terraform, pre-commit and mise go to `/cache`, so they stay out
of backups and can be deleted at any time. On Kubernetes, mount an `emptyDir` there. Devcontainers
get a shared `dev-workstation-cache` volume from the image label.

`go install` writes to `$HOME/go/bin`, on the home volume (`MISE_GO_SET_GOBIN=false` in the image;
mise would otherwise set `GOBIN` to the read-only bin directory of the Go install). That directory is
not on `PATH`: add it, or install the tool with `mise use -g go:<module>`.

There is no `sudo`, so add a tool with `mise use -g <tool>`, or a `mise.toml` in a repository
and `mise install`. These go to the home volume, and a repository's versions take priority over
the image's in interactive shells. Scripts get them through `mise exec`. `apt` packages have to be
added to the image.

`openssh-server` is installed so that a workspace can run `sshd` as `vscode` on an unprivileged port (the
`agent-workspace` template does; the image never starts it and ships no host keys).

For agent pods the image carries [Paseo](https://paseo.sh) (`paseo`), the push hook `/usr/local/bin/agent-ntfy`, the
Paseo plugin `/opt/paseo-plugins/platform-resume`, the agent rules in `/opt/agent-rules/` (orchestrator, sub-agent,
reviewer, models, cluster), `/usr/local/bin/review-watch`, the watch over the reviewer, and `/usr/local/bin/merge-gate`, which
decides whether the reviewer may approve a pull request. All but Paseo come from the
[agent-platform](https://github.com/mmalyska/agent-platform) commit in `AGENT_PLATFORM_SHA`. The hooks that call
`agent-ntfy` are system-wide (`/etc/claude-code/managed-settings.d/agent-ntfy.json`, `/etc/codex/hooks.json`); they do
nothing unless `NTFY_URL` and `NTFY_TOKEN` are set. The Claude Code file also turns off AI attribution in commits and pull
requests. All of these are owned by root, so an agent cannot change them. The image never starts Paseo:
a pod that wants it runs `paseo daemon run` and enables the plugin in its Paseo config. Paseo's own update button does
not work here, since `/opt/mise` is not writable: update the image instead.

The user is `vscode`, UID 1000. The mise and direnv hooks are in
`/etc/bash.bashrc` and the git defaults in `/etc/gitconfig`. Claude Code's auto-updater is
off, since `/opt/mise` is not writable: update the image instead.
