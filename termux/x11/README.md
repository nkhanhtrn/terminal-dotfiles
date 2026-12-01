# Termux X11 desktop (openbox + tint2 "vibe" session)

A lightweight openbox desktop for the [termux-x11](https://github.com/termux/termux-x11)
app: WM + bottom taskbar, with borderless desktop widgets (matrix rain, htop,
system monitor, pi-serve status, clock) laid out in 3 columns fitted to the
live screen size.

## Packages

Installed by `install.sh termux` (only when openbox is missing) from
`x11-repo` / `tur-repo`:

    termux-x11-nightly openbox tint2 st xorg-xrdb htop cmatrix figlet
    xdotool xorg-xdpyinfo firefox pcmanfm mousepad

Also needs the **Termux:Widget** add-on app for the home-screen launcher,
and the **Termux:X11** app itself: `pkg install termux-x11-nightly` pulls
only the in-termux loader — the X server runs from the app APK, which must
come from the same source as the package, the termux-x11 GitHub *nightly*
release (`termux-x11-universal-release.apk`; F-Droid/Play APKs fail the
loader's signing-key check). `install.sh termux` downloads it and installs
via adb when wireless debugging is up, else opens the system installer —
tap *Install* (first time: allow "Install unknown apps" for Termux).

On a fresh install the `xdg-utils` postinst fails unless File::MimeInfo is
pre-sideloaded — inside Termux's `cpan` wrapper `$^X` is the wrapper itself,
not perl, so every build dies with "No 'Makefile' created"; `install.sh`
invokes the client through perl for the sideload (LEARN.md L005). A package
whose postinst fails stays half-configured and blocks every package
depending on it; repair with `dpkg --configure -a`.

## Layout

| file in repo                        | deployed to                                |
| ----------------------------------- | ------------------------------------------ |
| `bin/x11-session`                   | `$PREFIX/bin/x11-session`                  |
| `bin/desk-clock`                    | `$PREFIX/bin/desk-clock`                   |
| `bin/pi-serve-status`               | `$PREFIX/bin/pi-serve-status`              |
| `openbox/rc.xml`                    | `~/.config/openbox/rc.xml`                 |
| `openbox/menu.xml`                  | `~/.config/openbox/menu.xml`               |
| `tint2/tint2rc`                     | `~/.config/tint2/tint2rc`                  |
| `Xresources`                        | `~/.Xresources` (loaded by `x11-session`)  |
| `applications/openbox-menu.desktop` | `~/.local/share/applications/`             |

Termux:Widget shortcuts live in [`../widgets/`](../widgets/):

| file in repo          | deployed to                      | what it does                          |
| --------------------- | -------------------------------- | ------------------------------------- |
| `widgets/desktop`     | `~/.shortcuts/desktop`           | launch/focus the X11 desktop          |
| `widgets/pi-serve`    | `~/.shortcuts/tasks/pi-serve`    | start pi-serve if not already up      |
| `widgets/x11-settings`| `$PREFIX/bin/x11-settings`       | open the Termux:X11 app preferences    |

## Launch

Tap the **desktop** Termux:Widget shortcut, or from a shell:

    termux-x11 :0 -xstartup "$PREFIX/bin/x11-session"

Widgets re-fit to screen rotation on the next session start.
`x11-session <cmd>` also execs an app once the session is up.

## Font scaling

X11 has no global DPI scaling: on a 440-DPI phone panel a default 96-DPI
font renders ~2.5x smaller than Android's UI. `~/.Xresources` sets
`Xft.dpi: 240` (GTK/Qt/firefox/pcmanfm/mousepad/st respect it); the
widgets use `st` at `DejaVu Sans Mono:pixelsize=24` — aterm is avoided
because Termux's build has no Xft (core bitmap fonts only, no scaling).
Tweak the dpi, or the font + `CW`/`CH` cell size in `x11-session`.

Openbox reads `Xft.dpi` at startup only, and sizes its chrome (borders,
titlebar buttons, menu rows) in pixels regardless of dpi — the dotfiles
ship a copy of the `Onyx-black` theme in `themes/` with those metrics
scaled ~2.5x, deployed to `~/.themes/` (overrides the pkg copy).

Do **not** add `GDK_DPI_SCALE`/`QT_SCALE_FACTOR`: with no XSETTINGS daemon
GTK3, Qt and Firefox all read `Xft.dpi` from the X server directly, so
env-var scaling double-applies (Firefox at 6x). `Xft.dpi` is the one knob.
Openbox reads it only at startup — after changing it run `openbox --replace`.

The session script waits for the X server to answer before `xrdb -merge`
(`-xstartup` fires before the server accepts clients and a stale socket
makes `xrdb` return 0 while storing nothing) and verifies the resource took.

## Input

`install.sh termux` sends the app's preferences as broadcasts
(`install_termux_x11_prefs`): **no extra-keys row** and **touchMode =
Simulated touchscreen**. Change either in the app's own settings —
`x11-settings` from a shell, or tap the app's notification — or with
`termux-x11-preference touchMode:N`:

| touchMode | finger | tap | pinch-zoom |
|---|---|---|---|
| 1 Trackpad (default) | drags a relative cursor | clicks at the cursor | yes |
| 2 Simulated touchscreen | pointer at the finger | clicks at the finger | **yes** |
| 3 Touch | raw touch to the X app | clicks at the finger | **no** — the two fingers go to the app |

Pinch-zoom is also always available from the extra-keys bar
(`ZOOM_IN`/`ZOOM_OUT`/`ZOOM_RESET`, as popups on END/PGUP/KEYBOARD).

**Keyboard shortcuts need a physical keyboard.** Android soft keyboards
deliver *text*, not key events: Termux:X11 only sends real `Ctrl`/`Alt`/
`Meta` key events when a hardware keyboard holds them (see
`InputEventSender.sendKeyEvent`: unmodified soft-keyboard keys go out as
`sendTextEvent`, which is why `Ctrl+T` in Firefox does nothing from
Gboard). With the extra-keys bar hidden there is no on-screen Ctrl at all —
pair a BT/USB keyboard, or re-enable the bar (`showAdditionalKbd: true`).
