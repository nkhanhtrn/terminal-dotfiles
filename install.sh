#!/bin/bash
result=${1:-all}

####################### Installation Function ##########################
install_git () {
    echo -e "Install Git Configuration..."
    cp git/gitignore_global $HOME/.gitignore_global
    cp git/config $HOME/.gitconfig
}

clone_git () {
    if [ ! -d $1 ]; then
        git clone --recursive $2 $1
    fi
}

PI_SERVE_REPO="https://github.com/nkhanhtrn/pi-serve"

find_pi_sh () {
    for _d in "$HOME/pi-serve" "$HOME/code/pi-serve"; do
        for _p in "$_d/pi.sh" "$_d/scripts/pi.sh"; do
            if [ -f "$_p" ]; then
                echo "$_p"
                return 0
            fi
        done
    done
    return 1
}

install_nvm () {
    # shell integration (loading nvm.sh + completions) is owned by zsh/config
    # via the oh-my-zsh nvm plugin — so clone the repo directly and never run
    # nvm's curl installer, which would append rc lines to ~/.zshrc
    if [ ! -s "$HOME/.nvm/nvm.sh" ]; then
        echo -e "Install NVM..."
        if [ ! -d "$HOME/.nvm/.git" ]; then
            # ~/.nvm may already hold runtime state (alias/, versions/, .cache/)
            # — graft a checkout around it in place: a fresh clone refuses the
            # non-empty dir and rm -rf would delete installed node versions
            git -C "$HOME/.nvm" init -q
            git -C "$HOME/.nvm" remote add origin https://github.com/nvm-sh/nvm.git
        fi
        # retried on later runs while nvm.sh is missing (self-healing)
        git -C "$HOME/.nvm" fetch -q --depth 1 origin master \
            && git -C "$HOME/.nvm" checkout -q -f -B master FETCH_HEAD
    fi
    export NVM_DIR="$HOME/.nvm"
    # shellcheck disable=SC1091
    [ -s "$NVM_DIR/nvm.sh" ] && source "$NVM_DIR/nvm.sh"
    if ! command -v nvm &> /dev/null; then
        echo -e "NVM not usable (clone or source failed); re-run later with './install.sh nvm'." >&2
        return 0
    fi
    # node: latest LTS (the 'stable' line), aliased as default so every
    # shell starts with node on PATH even before `nvm use`
    if [ "$(nvm version 'lts/*')" = "N/A" ]; then
        echo -e "Install Node.js LTS..."
        nvm install --lts || {
            echo -e "Node.js install failed; re-run later with './install.sh nvm'." >&2
            return 0
        }
    fi
    nvm alias default 'lts/*' >/dev/null
}

install_zsh () {
    echo -e "Install ZSH configuration..."
    clone_git "$HOME/.oh-my-zsh" "https://github.com/ohmyzsh/ohmyzsh.git"
    clone_git "$HOME/.oh-my-zsh/plugins/zsh-autosuggestions" "https://github.com/zsh-users/zsh-autosuggestions"
    clone_git "$HOME/.oh-my-zsh/plugins/zsh-autocomplete" "https://github.com/marlonrichert/zsh-autocomplete"
    clone_git "$HOME/.oh-my-zsh/plugins/zsh-syntax-highlighting" "https://github.com/zsh-users/zsh-syntax-highlighting"
    # jump: `j name<Tab>` cds to a project folder under the JUMP_ROOTS.
    # custom/plugins/ is the sanctioned home for user plugins — never
    # overwrite the stock plugin in plugins/ (tracked by the omz checkout)
    mkdir -p "$HOME/.oh-my-zsh/custom/plugins/jump"
    cp zsh/plugins/jump/jump.plugin.zsh "$HOME/.oh-my-zsh/custom/plugins/jump/"
	cp zsh/config $HOME/.zshrc
}


install_vim () {
    echo -e "Install Vim..."
    curl -fLo ~/.vim/autoload/plug.vim --create-dirs \
            https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
    cp vim/config $HOME/.vimrc
}
    

install_fonts () {
    echo -e "Install Fonts..."
    cp -r fonts $HOME/.fonts
}

install_desktop () {
	echo -e "Install Desktop shortcuts..."
	cp desktop/* $HOME/.local/share/applications/
}

install_yazi () {
    echo -e "Install Yazi Configuration..."
    # yazi itself comes from brew (brew install yazi)
    mkdir -p $HOME/.config/yazi
    cp yazi/yazi.toml $HOME/.config/yazi/yazi.toml
}

install_tmux () {
    echo -e "Install Tmux Configuration..."
    clone_git "$HOME/.tmux/plugins/tpm" "https://github.com/tmux-plugins/tpm.git"

    # resolve zsh path robustly (command -v fails in restricted PATHs)
    ZSH_PATH=""
    for _c in "$(command -v zsh 2>/dev/null)" \
              /home/linuxbrew/.linuxbrew/bin/zsh \
              /usr/bin/zsh /bin/zsh; do
        if [ -x "$_c" ]; then ZSH_PATH="$_c"; break; fi
    done
    ZSH_PATH="${ZSH_PATH:-$SHELL}"
    sed "s|ZSH_PATH|${ZSH_PATH}|g" tmux/config > $HOME/.tmux.conf
    # install plugins: tpm's installer needs a tmux server with config sourced
    if [ -x "$HOME/.tmux/plugins/tpm/bin/install_plugins" ]; then
        tmux start-server 2>/dev/null || true
        # create a throwaway session if none exists, so source-file has a server
        if ! tmux ls &>/dev/null; then
            tmux new-session -d -s _tpm_install
            _OCD_CLEANUP=1
        fi
        tmux source-file "$HOME/.tmux.conf" 2>/dev/null || true
        "$HOME/.tmux/plugins/tpm/bin/install_plugins"
        [ -n "$_OCD_CLEANUP" ] && tmux kill-session -t _tpm_install 2>/dev/null || true
    fi
}

install_pi_serve () {
    echo -e "Install pi-serve..."
    PI_SH="$(find_pi_sh || true)"
    if [ -z "$PI_SH" ]; then
        echo -e "No checkout found, cloning pi-serve..."
        clone_git "$HOME/pi-serve" "$PI_SERVE_REPO"
        PI_SH="$HOME/pi-serve/pi.sh"
    fi
    if ! command -v node &>/dev/null; then
        echo -e "pi-serve needs Node.js, skipping setup. Install it ('./install.sh nvm' + new shell, or 'pkg install nodejs' on Termux), then re-run './install.sh pi-serve'." >&2
        return 0
    fi
    # pi.sh setup wires everything itself: systemd user unit (+linger) on
    # Linux, plain background start otherwise, and the Termux:Boot hook
    # pinned to the deployed checkout.
    if ! bash "$PI_SH" setup; then
        echo -e "pi-serve setup failed; re-run later with: bash $PI_SH setup" >&2
    fi
}

install_termux_pi () {
    # Termux-only runtime deps: nodejs from the Termux repo + the pi agent
    # installer (pi needs Node >= 22.19; Termux's nodejs pkg satisfies it).
    if ! command -v pkg &>/dev/null; then
        echo -e "pkg not found, skipping pi/nodejs setup..."
        return 0
    fi
    # install node only when missing: auto-upgrading can pull a node built
    # against a newer libicu than the mirrors serve (mirror desync => broken
    # node); upgrade explicitly with pkg upgrade instead
    if ! command -v node &>/dev/null; then
        echo -e "Install Node.js (pkg)..."
        pkg install -y nodejs libicu
    else
        echo -e "Node.js $(node --version 2>/dev/null || echo 'BROKEN') already installed, skipping"
    fi
    if ! node --version &>/dev/null; then
        echo -e "node is installed but won't run (node/libicu mismatch). Fix: termux-change-repo (pick one mirror), then apt install --allow-downgrades nodejs=<repo version>" >&2
        return 1
    fi
    echo -e "Install pi agent..."
    if ! command -v pi &>/dev/null; then
        curl -fsSL https://pi.dev/install.sh | sh
    else
        echo -e "pi already installed at $(command -v pi), skipping (pi update self to upgrade)"
    fi
}

install_termux_x11 () {
    # openbox desktop for the termux-x11 app: session script, WM/panel
    # configs and desktop widgets (see termux/x11/README.md). Packages are
    # installed only when openbox is missing — pkg upgrades stay manual.
    if ! command -v openbox &>/dev/null; then
        echo -e "Install X11 packages (pkg)..."
        pkg install -y x11-repo tur-repo
        # xdg-utils (dep chain openbox -> obconf-qt -> qt6-qtbase) has a
        # postinst running `cpan -Ti File::MimeInfo`; inside the cpan
        # wrapper $^X is the cpan script itself (Termux shebang quirk), so
        # CPAN execs `cpan Makefile.PL` instead of `perl Makefile.PL`,
        # fails, and leaves the whole qt6 chain unconfigured with dpkg
        # erroring out. Pre-sideload the module by invoking the client
        # through perl (LEARN.md L005) so the postinst sees it up to date.
        pkg install -y perl make
        PERL_MM_USE_DEFAULT=1 perl "$PREFIX/bin/cpan" -Ti File::MimeInfo \
            </dev/null \
            || echo -e "File::MimeInfo sideload failed; the xdg-utils postinst will fail too — retry, then 'dpkg --configure -a'." >&2
        pkg install -y termux-x11-nightly openbox tint2 st xorg-xrdb htop cmatrix figlet \
            xdotool xorg-xdpyinfo firefox pcmanfm mousepad   # also in termux/packages.txt
        # finish any package a failed postinst left half-configured
        dpkg --configure -a || true
    else
        echo -e "openbox already installed, skipping X11 packages"
    fi
    echo -e "Install X11 session configs..."
    cp "$HERE/termux/x11/bin/x11-session"     "$PREFIX/bin/x11-session"
    cp "$HERE/termux/x11/bin/desk-clock"      "$PREFIX/bin/desk-clock"
    cp "$HERE/termux/x11/bin/pi-serve-status" "$PREFIX/bin/pi-serve-status"
    chmod 755 "$PREFIX/bin/x11-session" "$PREFIX/bin/desk-clock" "$PREFIX/bin/pi-serve-status"
    mkdir -p "$HOME/.config/openbox" "$HOME/.config/tint2" \
             "$HOME/.local/share/applications" "$HOME/.shortcuts"
    cp "$HERE/termux/x11/openbox/rc.xml"          "$HOME/.config/openbox/rc.xml"
    cp "$HERE/termux/x11/openbox/menu.xml"        "$HOME/.config/openbox/menu.xml"
    # openbox theme: the stock Onyx-black with phone-scaled chrome (borders,
    # titlebar buttons, menu padding — sized in px, never from Xft.dpi);
    # ~/.themes overrides the pkg copy of the same name
    mkdir -p "$HOME/.themes/Onyx-black/openbox-3"
    cp "$HERE/termux/x11/themes/Onyx-black/openbox-3/themerc" \
       "$HOME/.themes/Onyx-black/openbox-3/themerc"
    cp "$HERE/termux/x11/tint2/tint2rc"           "$HOME/.config/tint2/tint2rc"
    # X resources (Xft.dpi font scaling for phone panels — without it X11
    # apps draw at 96 DPI, ~2.7x smaller than Android's 440-DPI UI)
    cp "$HERE/termux/x11/Xresources"             "$HOME/.Xresources"
    cp "$HERE/termux/x11/applications/openbox-menu.desktop" \
       "$HOME/.local/share/applications/openbox-menu.desktop"
    # Termux:Widget shortcuts (need the Termux:Widget add-on app):
    # desktop -> launch/focus the X11 session, tasks/pi-serve -> start the server
    cp "$HERE/termux/widgets/desktop" "$HOME/.shortcuts/desktop"
    cp "$HERE/termux/widgets/x11-settings" "$HOME/.shortcuts/x11-settings"
    mkdir -p "$HOME/.shortcuts/tasks"
    cp "$HERE/termux/widgets/pi-serve" "$HOME/.shortcuts/tasks/pi-serve"
    chmod 700 "$HOME/.shortcuts/desktop" "$HOME/.shortcuts/x11-settings" "$HOME/.shortcuts/tasks/pi-serve"
    # `x11-settings` from a shell: the app's preferences activity (its main
    # activity is not launchable from Termux on recent One UI, this one is)
    cp "$HERE/termux/widgets/x11-settings"     "$PREFIX/bin/x11-settings"
    chmod 755 "$PREFIX/bin/x11-settings"

    install_termux_x11_app
    install_termux_x11_prefs
}

install_termux_x11_app () {
    # Termux:X11 Android app — the X server itself. The termux-x11-nightly
    # pkg ships only a loader ($PREFIX/bin/termux-x11 -> app_process with
    # loader.apk) that loads the server classes from the installed app and
    # verifies its signing key first, so the APK must come from the
    # package's source: the termux-x11 GitHub 'nightly' release (the
    # x11-repo pkg is a repack of that release's tarball; F-Droid/Play
    # builds fail the key check). Only the keystore is pinned, not the
    # commit, so APK/package version skew is fine. universal = any ABI;
    # the sharedUid variant needs com.termux's own signing key and
    # refuses to install next to a Play-store Termux.
    if pm list packages 2>/dev/null | grep -q '^package:com\.termux\.x11$'; then
        echo -e "Termux:X11 app already installed, skipping"
        return 0
    fi
    echo -e "Install Termux:X11 app (nightly)..."
    # prefer the phone's Download folder (visible to file managers; needs
    # termux-setup-storage), fall back to Termux-internal ~/downloads
    _x11dir="$HOME/storage/downloads"
    [ -d "$_x11dir" ] || _x11dir="$HOME/downloads"
    _x11apk="$_x11dir/termux-x11-universal-release.apk"
    mkdir -p "$(dirname "$_x11apk")"
    if ! curl -fL "https://github.com/termux/termux-x11/releases/download/nightly/termux-x11-universal-release.apk" -o "$_x11apk"; then
        echo -e "Download failed — sideload termux-x11-universal-release.apk from https://github.com/termux/termux-x11/releases/tag/nightly" >&2
        return 0
    fi
    # adb install if wireless debugging is up, else the system installer
    # (first time it also asks to allow 'Install unknown apps' for Termux)
    adb connect 127.0.0.1:42329 >/dev/null 2>&1 || true
    if adb devices 2>/dev/null | grep -q $'\tdevice$'; then
        echo -e "Installing via adb (silent)..."
        adb install -r "$_x11apk" || termux-open "$_x11apk"
    else
        echo -e "Opening the system installer — tap Install..."
        termux-open "$_x11apk"
    fi
    return 0
}

install_termux_x11_prefs () {
    # Termux:X11 app preferences (same as its settings screen; sent as a
    # broadcast, applied live / on next launch). Install-time defaults:
    #   showAdditionalKbd=false  no extra-keys row (a physical keyboard is
    #                            the shortcut path; soft keyboards can only
    #                            send text, never a held Ctrl/Alt)
    #   touchMode=2              "Simulated touchscreen": tap = click at the
    #                            finger AND pinch-zoom still works. (1 = the
    #                            default Trackpad: relative drag, reads as
    #                            "touch not working"; 3 = Touch: raw touches to
    #                            the X client, which disables viewer zoom — the
    #                            two fingers belong to the app then)
    #   notificationButton0/1    the app's notification is the only built-in
    #                            way to reach settings while it runs (the
    #                            activity has no launcher icon): tap or the
    #                            first button = settings, second = extra-keys
    #                            bar toggle (replaces the default 'exit')
    # Anything else stays at the app default. Undo in the app's preferences.
    command -v am &>/dev/null || return 0
    _x11pref() {
        /system/bin/am broadcast -a com.termux.x11.CHANGE_PREFERENCE -p com.termux.x11 \
            -e "$1" "$2" >/dev/null 2>&1
    }
    echo -e "Setup Termux:X11 preferences (no extra keys bar, touch input)..."
    _x11pref showAdditionalKbd false
    _x11pref additionalKbdVisible false
    _x11pref touchMode 2
    _x11pref notificationButton0Action "open preferences"
    _x11pref notificationButton1Action "toggle additional key bar"
}

install_termux_android_dev () {
    # on-device Android build toolchain — own repo (setup.sh bootstraps
    # packages + sdk/android.jar once, run it manually after install)
    if [ -d "$HOME/android-dev" ] && [ ! -d "$HOME/android-dev/.git" ]; then
        # clone_git skips silently when the dir exists; pre-repo scratch
        # content (the manual zipalign experiments) would block the clone
        _adbak="$HOME/android-dev-old"
        [ -e "$_adbak" ] && _adbak="$HOME/android-dev-old-$(date +%s)"
        echo -e "~/android-dev is not a git checkout, moving it to $_adbak..."
        mv "$HOME/android-dev" "$_adbak"
    fi
    clone_git "$HOME/android-dev" "git@github.com:nkhanhtrn/android-termux-toolchain.git"
    [ -f "$HOME/android-dev/setup.sh" ] \
        && echo -e "android-dev ready — one-time bootstrap: bash ~/android-dev/setup.sh"
}

install_termux () {
    # Termux-only: the main app provides ~/.termux
    if [ ! -d "$HOME/.termux" ]; then
        echo -e "Not Termux, skipping..."
        return 0
    fi
    echo -e "Install Termux Configuration..."
    mkdir -p "$HOME/.termux"
    cp termux/termux.properties "$HOME/.termux/termux.properties"
    # make zsh the login shell: $PREFIX/bin/login execs the ~/.termux/shell
    # symlink (bash when absent) — without this, app sessions run bash and
    # never source ~/.zshrc, so the tmux auto-start and the pi()/vim()
    # wrappers stay dead (they only load inside tmux panes). chsh is
    # idempotent; undo with `chsh -s ""` to restore the default shell.
    [ -x "$PREFIX/bin/zsh" ] && chsh -s zsh
    # tmux extras (Termux-only bindings, sourced by ~/.tmux.conf if present)
    cp termux/tmux-extra.conf "$HOME/.tmux.conf.termux"
    # autostart tmux at device boot (Termux:Boot); pi-serve's boot hook is
    # owned by pi.sh setup, not by dotfiles
    mkdir -p "$HOME/.termux/boot"
    cp "$HERE/termux/boot/tmux-start" "$HOME/.termux/boot/tmux-start"
    chmod 700 "$HOME/.termux/boot/tmux-start"
    command -v termux-reload-settings &>/dev/null && termux-reload-settings

    # shared-storage access (~/storage/downloads -> the phone's Download
    # folder, etc.): pops an "Allow" dialog on the first run — needs a tap,
    # with the Termux app in the foreground. Skipped when already granted;
    # the X11 app download below lands in Download only when this ran.
    if [ ! -d "$HOME/storage" ] && command -v termux-setup-storage &>/dev/null; then
        echo -e "Setup shared storage (tap Allow on the dialog)..."
        termux-setup-storage \
            || echo -e "Storage permission not granted — run 'termux-setup-storage' later; APKs fall back to ~/downloads." >&2
    fi

    install_termux_packages
    install_termux_pi
    install_termux_x11
    install_termux_android_dev
}

install_termux_packages () {
    # every Termux package this setup uses, one per line in
    # termux/packages.txt (name, or name=version to pin). Installed with a
    # single apt transaction; already-installed ones are no-ops. To add a
    # package: edit the list (or `pkg install` it once and add it here).
    [ -s "$HERE/termux/packages.txt" ] || { echo -e "termux/packages.txt missing" >&2; return 0; }
    echo -e "Install Termux packages ($(grep -cvE '^(#|$)' "$HERE/termux/packages.txt") from termux/packages.txt)..."
    DEBIAN_FRONTEND=noninteractive apt-get install -y \
        -o Dpkg::Options::=--force-confold \
        $(grep -vE '^(#|$)' "$HERE/termux/packages.txt") 2>&1 | grep -E "^(E:|Setting up (firefox|openjdk|zsh|tmux|nodejs|termux-x11))" || true
    dpkg --configure -a || true
}

install_ubuntu () {
	echo -e "Install Ubuntu container..."
	toolbox create --distro ubuntu --release 24.04 "ubuntu-24.04" 
	toolbox run -c "ubuntu-24.04" sudo apt update -y
	toolbox run -c "ubuntu-24.04" sudo apt upgrade
	toolbox run -c "ubuntu-24.04" sudo apt install libgl1 libfontconfig1 libnss3 libasound2t64 libharfbuzz0b libthai0 -y
}

install_bazzite_fixes () {
	echo -e "Apply Bazzite system fixes..."
	# disable the press-and-hold diacritics popup on Plasma systems
	if command -v kwriteconfig6 &>/dev/null; then
		"$HERE/scripts/fix-keyboard-hold.sh"
	else
		echo -e "No Plasma keyboard config tool found, skipping keyboard fix..."
	fi
}

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

is_termux () {
    # Termux exports TERMUX_VERSION and puts its prefix under .../com.termux
    [ -n "${TERMUX_VERSION:-}" ] && return 0
    case "${PREFIX:-}" in *com.termux*) return 0 ;; esac
    return 1
}

echo -e "=================== INSTALL ========================="
case "$result" in
    all)
        if is_termux; then
            # Termux preset: no desktop entries/fonts/nvm — nodejs comes from
            # pkg and pi from the installer (both in install_termux)
            install_vim && install_git && install_zsh && install_tmux && install_yazi && install_pi_serve && install_termux
        else
            install_vim && install_git && install_fonts && install_nvm && install_zsh && install_desktop && install_tmux && install_yazi && install_pi_serve && install_termux
        fi
        ;;
    z13)
        install_vim && install_git && install_fonts && install_nvm && install_zsh && install_desktop && install_tmux && install_yazi && install_pi_serve && install_termux
        ;;
    bazzite)
        install_vim && install_git && install_fonts && install_nvm && install_zsh && install_desktop && install_tmux && install_yazi && install_pi_serve && install_termux && install_bazzite_fixes
        ;;
    vim)     install_vim ;;
    git)     install_git ;;
    fonts)   install_fonts ;;
    nvm)     install_nvm ;;
    zsh)     install_zsh ;;
    desktop) install_desktop ;;
    tmux)    install_tmux ;;
    yazi)    install_yazi ;;
    pi-serve) install_pi_serve ;;
    termux)  install_termux ;;
    *)
        echo "unknown target: '$result' (all | z13 | bazzite | vim | git | fonts | nvm | zsh | desktop | tmux | yazi | pi-serve | termux)" >&2
        exit 2
        ;;
esac

# 'z13' preset: also install the power-profile shortcuts + GPU clock caps
if [ "$result" = "z13" ]; then
    "$HERE/power-profiles/install.sh"
fi

# finishing message
read -sp "Installation finished. Press ENTER to continue..."
echo -e ""
exit 0
