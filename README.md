# terminal-dotfiles

This is the back-up of my terminal dotfiles.

## pi-serve

[pi-serve](https://github.com/nkhanhtrn/pi-serve) is a first-class target:

```sh
./install.sh pi-serve      # standalone
./install.sh all           # included in the full preset (also z13/bazzite)
```

The installer reuses an existing checkout if it finds one (`~/pi-serve`,
`~/code/pi-serve`, each with `pi.sh` or `scripts/pi.sh`), otherwise
clones the repo to `~/pi-serve`, then runs `pi.sh setup`, which wires startup
per platform:

- **Linux**: systemd user unit `pi.service` (enabled + linger) — starts at
  boot. `systemctl --user status pi.service` to check.
- **Termux**: background start + a Termux:Boot hook that `pi.sh setup`
  installs itself (pinned to the deployed checkout) — starts at device boot
  via the [Termux:Boot](https://wiki.termux.com/wiki/Termux:Boot) app (open
  it once after installing).

Node.js is required (`./install.sh nvm` on Linux, `pkg install nodejs` on
Termux); without it the target warns and skips.

## Termux packages (Termux only)

On Termux, `./install.sh` installs every package this setup uses from
one list, [`termux/packages.txt`](termux/packages.txt) — one name per
line, grouped by purpose (shell/cli, android-dev toolchain, X11 desktop),
`name=version` to pin. apt resolves dependencies, so only packages chosen
by name belong there. To add one: edit the list (or `pkg install` it once
and add it here). `./install.sh termux` re-runs it; already-installed
packages are no-ops.
