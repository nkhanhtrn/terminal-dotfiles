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
        pkg install -y termux-x11-nightly openbox tint2 aterm cmatrix figlet \
            xdotool xorg-xdpyinfo firefox pcmanfm mousepad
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
    cp "$HERE/termux/x11/tint2/tint2rc"           "$HOME/.config/tint2/tint2rc"
    cp "$HERE/termux/x11/applications/openbox-menu.desktop" \
       "$HOME/.local/share/applications/openbox-menu.desktop"
    # Termux:Widget shortcuts (need the Termux:Widget add-on app):
    # desktop -> launch/focus the X11 session, tasks/pi-serve -> start the server
    cp "$HERE/termux/widgets/desktop" "$HOME/.shortcuts/desktop"
    mkdir -p "$HOME/.shortcuts/tasks"
    cp "$HERE/termux/widgets/pi-serve" "$HOME/.shortcuts/tasks/pi-serve"
    chmod 700 "$HOME/.shortcuts/desktop" "$HOME/.shortcuts/tasks/pi-serve"
}

install_termux_android_dev () {
    # on-device Android build toolchain — own repo (setup.sh bootstraps
    # packages + sdk/android.jar once, run it manually after install)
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
    # tmux extras (Termux-only bindings, sourced by ~/.tmux.conf if present)
    cp termux/tmux-extra.conf "$HOME/.tmux.conf.termux"
    # autostart tmux at device boot (Termux:Boot); pi-serve's boot hook is
    # owned by pi.sh setup, not by dotfiles
    mkdir -p "$HOME/.termux/boot"
    cp "$HERE/termux/boot/tmux-start" "$HOME/.termux/boot/tmux-start"
    chmod 700 "$HOME/.termux/boot/tmux-start"
    command -v termux-reload-settings &>/dev/null && termux-reload-settings

    install_termux_pi
    install_termux_x11
    install_termux_android_dev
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
