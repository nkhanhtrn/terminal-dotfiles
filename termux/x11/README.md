# Termux X11 desktop (openbox + tint2 "vibe" session)

A lightweight openbox desktop for the [termux-x11](https://github.com/termux/termux-x11)
app: WM + bottom taskbar, with borderless desktop widgets (matrix rain, htop,
system monitor, pi-serve status, clock) laid out in 3 columns fitted to the
live screen size.

## Packages

Installed by `install.sh termux` (only when openbox is missing) from
`x11-repo` / `tur-repo`:

    termux-x11-nightly openbox tint2 aterm cmatrix figlet xdotool
    xorg-xdpyinfo firefox pcmanfm mousepad

Also needs the **Termux:Widget** add-on app for the home-screen launcher,
and the **Termux:X11** app itself (`pkg install termux-x11-nightly` pulls
the in-termux launcher; the X server app from F-Droid/Play).

## Layout

| file in repo                        | deployed to                                |
| ----------------------------------- | ------------------------------------------ |
| `bin/x11-session`                   | `$PREFIX/bin/x11-session`                  |
| `bin/desk-clock`                    | `$PREFIX/bin/desk-clock`                   |
| `bin/pi-serve-status`               | `$PREFIX/bin/pi-serve-status`              |
| `openbox/rc.xml`                    | `~/.config/openbox/rc.xml`                 |
| `openbox/menu.xml`                  | `~/.config/openbox/menu.xml`               |
| `tint2/tint2rc`                     | `~/.config/tint2/tint2rc`                  |
| `applications/openbox-menu.desktop` | `~/.local/share/applications/`             |

Termux:Widget shortcuts live in [`../widgets/`](../widgets/):

| file in repo          | deployed to                      | what it does                          |
| --------------------- | -------------------------------- | ------------------------------------- |
| `widgets/desktop`     | `~/.shortcuts/desktop`           | launch/focus the X11 desktop          |
| `widgets/pi-serve`    | `~/.shortcuts/tasks/pi-serve`    | start pi-serve if not already up      |

## Launch

Tap the **desktop** Termux:Widget shortcut, or from a shell:

    termux-x11 :0 -xstartup "$PREFIX/bin/x11-session"

Widgets re-fit to screen rotation on the next session start.
`x11-session <cmd>` also execs an app once the session is up.
