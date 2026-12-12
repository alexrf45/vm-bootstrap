#!/bin/bash

set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

# Everything here lands in the invoking user's $HOME, so refuse root: under sudo
# $HOME is /root while the dotfiles/group changes would target the caller.
if [ "$(id -u)" -eq 0 ]; then
  echo "[!] run this as the target user, not root — it installs into \$HOME" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$SCRIPT_DIR/dotfiles"
TARGET_USER="$(id -un)"

# SCRT owns the shell config (resources/zsh + starship.toml + tmux.conf). The lab
# firstboot already clones SCRT and passes SCRT_DIR; standalone runs clone it.
SCRT_REPO="${SCRT_REPO:-https://github.com/alexrf45/SCRT.git}"
SCRT_DIR="${SCRT_DIR:-}"

# Kali has no i3blocks-contrib package and the bar's blocks live in that repo.
I3BLOCKS_CONTRIB_REF="9d66d81da8d521941a349da26457f4965fd6fcbd"
SOPS_FALLBACK_VERSION="v3.13.3"

echo "============================================"
echo "[$(date)] First-boot setup starting (user=$TARGET_USER)..."
echo "============================================"

base_desktop_install() {
  sudo apt-get install -y \
    lightdm lightdm-gtk-greeter i3-wm i3blocks \
    i3lock i3status dmenu feh man-db flameshot \
    curl wget papirus-icon-theme \
    rofi rtkit alsa-utils thermald fonts-anonymous-pro \
    pipewire-audio powerline network-manager-applet xterm xsel speech-dispatcher \
    gvfs openvpn pavucontrol zsh gnupg2 \
    pass inotify-tools notification-daemon bluez \
    links ffmpeg rsync upx-ucl wget tmux tmuxp unzip \
    gzip p7zip-full rng-tools bash-completion zathura zathura-pdf-poppler poppler-data \
    ueberzug thunar sqlitebrowser sqlite3 python3 python3-pip \
    python3-requests python3-virtualenv pipx remmina \
    terminator alacritty kitty yq ripgrep jq age neovim \
    nodejs npm yarnpkg \
    pulseaudio-utils playerctl \
    starship zsh-autosuggestions zsh-syntax-highlighting \
    fzf zoxide bat fd-find \
    qemu-guest-agent spice-vdagent
}

directory_setup() {
  mkdir -p "$HOME/.config/alacritty/" \
    "$HOME/.local/bin" \
    "$HOME/.config/pictures" \
    "$HOME/.config/i3" \
    "$HOME/.config/rofi" \
    "$HOME/.ssh" \
    "$HOME/.zsh" \
    "$HOME/.miniplug/plugins" \
    "$HOME/projects" \
    "$HOME/.docker" \
    "$HOME/.logs" \
    "$HOME/.downloads"
}

# Iosevka/JetBrainsMono for the terminals, UbuntuMono for the i3 bar font.
font_install() {
  mkdir -p "$HOME/.local/share/fonts/"
  (
    cd "$HOME/.downloads"
    for f in Iosevka JetBrainsMono UbuntuMono; do
      if find "$HOME/.local/share/fonts" -iname "${f}NerdFont*" -print -quit | grep -q .; then
        echo "[=] $f Nerd Font already installed, skipping."
        continue
      fi
      wget -q "https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/${f}.zip"
      unzip -o "${f}.zip" -d "$HOME/.local/share/fonts/"
      rm -f "${f}.zip"
    done
  )
  fc-cache -f
}

ohmyzsh_install() {
  if [ ! -d "$HOME/.oh-my-zsh" ]; then
    RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
      sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
  fi
  # SCRT's .zshrc lists these two as oh-my-zsh plugins; Kali packages them, so
  # point oh-my-zsh at the packaged scripts instead of cloning them.
  for p in zsh-autosuggestions zsh-syntax-highlighting; do
    mkdir -p "$HOME/.oh-my-zsh/custom/plugins/$p"
    ln -sf "/usr/share/$p/$p.zsh" \
      "$HOME/.oh-my-zsh/custom/plugins/$p/$p.plugin.zsh"
  done
}

scrt_checkout() {
  if [ -n "$SCRT_DIR" ] && [ -d "$SCRT_DIR/resources/zsh" ]; then
    return
  fi
  SCRT_DIR="$HOME/.lab-bootstrap/scrt-resources"
  rm -rf "$SCRT_DIR"
  git clone --depth 1 "$SCRT_REPO" "$SCRT_DIR"
}

# The shell layer comes from SCRT so the VM matches the SCRT containers.
shell_config_install() {
  scrt_checkout
  local z="$SCRT_DIR/resources/zsh"
  # ~/.zsh is wholly bootstrap-owned and .zshrc sources every file in it, so
  # rebuild it: a prior image's layers (aws/kube/tf/history…) must not linger.
  rm -rf "$HOME/.zsh"
  mkdir -p "$HOME/.zsh"
  install -m0644 "$z/.zshrc" "$HOME/.zshrc"
  install -m0644 "$z/.zprofile" "$HOME/.zprofile"
  install -m0644 "$z/aliases" "$HOME/.zsh/aliases"
  install -m0644 "$z/functions.sh" "$HOME/.zsh/functions.sh"
  install -D -m0644 "$z/kali.zsh-theme" "$HOME/.oh-my-zsh/custom/themes/kali.zsh-theme"
  install -D -m0644 "$SCRT_DIR/resources/starship.toml" "$HOME/.config/starship.toml"
  install -m0644 "$SCRT_DIR/resources/tmux.conf" "$HOME/.tmux.conf"
  # Curated recall history, but never clobber a real one.
  [ -f "$HOME/.history" ] || install -m0600 "$z/history" "$HOME/.history"
  # /tmp/zsh-completions only exists in SCRT's container images.
  sed -i '/zsh-completions/d' "$HOME/.zshrc"
}

# Images provisioned before the fold still carry the alexrf45/dotfiles bare
# checkout. ~/.cfg existing is the signal those files came from that repo rather
# than from the user, so clear what we no longer install — identity files above
# all. Everything still wanted is reinstalled right after.
legacy_dotfiles_purge() {
  [ -d "$HOME/.cfg" ] || return 0
  echo "[*] clearing the legacy ~/.cfg dotfiles checkout"
  rm -rf "$HOME/.cfg" \
    "$HOME/.ssh/config" \
    "$HOME/.config/git/config" \
    "$HOME/.config/git/allowed_signers" \
    "$HOME/.config/1Password" \
    "$HOME/.config/k9s" \
    "$HOME/.local/share/k9s" \
    "$HOME/.config/lazygit" \
    "$HOME/.config/ncspot" \
    "$HOME/.local/share/applications/mGBA.desktop" \
    "$HOME/.gitignore"
  rm -rf "$HOME"/.config/nvim.bak.*
}

# Desktop layer (i3/rofi/kitty/nvim overlay) vendored alongside this
# script. The old bare-repo checkout of alexrf45/dotfiles is gone: it is frozen
# upstream and carried host-specific paths and personal identity files.
dotfiles_install() {
  rm -f "$HOME/.bashrc" "$HOME/.profile"
  cp -a "$DOTFILES_DIR/." "$HOME/"
  sudo chsh -s "$(command -v zsh)" "$TARGET_USER"
}

miniplug_install() {
  curl -sL --create-dirs \
    https://raw.githubusercontent.com/YerinAlexey/miniplug/refs/heads/master/miniplug.zsh \
    -o "$HOME/.miniplug/plugins/miniplug.zsh"
}

# LazyVim starter first; dotfiles_install then overlays colors/ + lua/plugins/.
neovim_config_install() {
  if [ ! -f "$HOME/.config/nvim/init.lua" ]; then
    git clone --depth 1 https://github.com/LazyVim/starter "$HOME/.config/nvim"
    rm -rf "$HOME/.config/nvim/.git"
  else
    echo "[=] neovim config already present, skipping LazyVim starter."
  fi
}

i3blocks_scripts_install() {
  local tmp
  tmp="$(mktemp -d)"
  git clone -q https://github.com/vivien/i3blocks-contrib.git "$tmp/contrib"
  git -C "$tmp/contrib" checkout -q "$I3BLOCKS_CONTRIB_REF"
  sudo install -d /usr/share/i3blocks
  for b in cpu_usage iface memory volume-pulseaudio; do
    sudo install -m0755 "$tmp/contrib/$b/$b" "/usr/share/i3blocks/$b"
  done
  rm -rf "$tmp"
}

aws_install() {
  (
    cd "$HOME/.downloads"
    curl -s "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
    unzip -oq awscliv2.zip
    sudo ./aws/install --update
    rm -rf aws awscliv2.zip
  )
}

docker_install() {
  if ! command -v docker &>/dev/null; then
    # get.docker.com keys its apt repo on the distro codename, which 404s on
    # kali-rolling — Kali packages docker itself.
    sudo apt-get install -y docker.io docker-compose
    sudo usermod -aG docker "$TARGET_USER"
    sudo systemctl enable docker
  else
    echo "[=] Docker already installed, skipping."
  fi
}

sops_install() {
  if ! command -v sops &>/dev/null; then
    local version
    # The releases API is rate-limited per IP; fall back to a pin.
    version="$(curl -fsSL "https://api.github.com/repos/getsops/sops/releases/latest" |
      grep -Po '"tag_name": "\K[^"]*' || true)"
    version="${version:-$SOPS_FALLBACK_VERSION}"
    sudo curl -fsSLo /usr/local/bin/sops \
      "https://github.com/getsops/sops/releases/download/${version}/sops-${version}.linux.amd64"
    sudo chmod +x /usr/local/bin/sops
  fi
}

greeter_install() {
  sudo install -m0644 "$SCRIPT_DIR/lightdm-gtk-greeter.conf" /etc/lightdm/lightdm-gtk-greeter.conf
  sudo install -m0644 "$SCRIPT_DIR/skull.jpg" /usr/share/pixmaps/nice.jpg
  sudo systemctl enable lightdm
}

# Merge our Firefox policy (force-install FoxyProxy + its 3 lab proxies via the
# 3rdparty managed-storage key, plus the bookmarks toolbar) into Kali's own
# distribution policies.json. Keep the distro's pristine copy and re-merge from
# it so a re-bake is idempotent rather than stacking.
firefox_policy_install() {
  local pol=/usr/lib/firefox-esr/distribution/policies.json
  local extra="$SCRIPT_DIR/firefox-policies-extra.json"
  sudo install -d "$(dirname "$pol")"
  [ -f "$pol" ] || echo '{"policies":{}}' | sudo tee "$pol" >/dev/null
  [ -f "$pol.vmb-orig" ] || sudo cp "$pol" "$pol.vmb-orig"
  jq -s '.[0] * .[1]' "$pol.vmb-orig" "$extra" | sudo tee "$pol" >/dev/null
}

# Debian ships the binary as `yarnpkg`; markdown-preview.nvim builds with `yarn`.
yarn_symlink() {
  [ -e /usr/local/bin/yarn ] || sudo ln -sf /usr/bin/yarnpkg /usr/local/bin/yarn
}

# No compositor on the VM: on QXL (no GL accel) picom pegs the CPU and flickers
# rofi. It ships an XDG autostart that runs independent of i3, and an image from
# an earlier bake still carries it, so purge rather than merely omit it.
picom_purge() {
  if dpkg -l picom 2>/dev/null | grep -q '^ii'; then
    sudo apt-get purge -y picom
  fi
}

sudo apt-get update
base_desktop_install
picom_purge
directory_setup
font_install
ohmyzsh_install
miniplug_install
neovim_config_install
legacy_dotfiles_purge
shell_config_install
dotfiles_install
i3blocks_scripts_install
aws_install
docker_install
sops_install
yarn_symlink
firefox_policy_install

# rust toolchain (unattended)
# ~/.cargo/bin is not on a non-login PATH, so test the path, not the command.
if [ ! -x "$HOME/.cargo/bin/rustup" ]; then
  curl --proto '=https' --tlsv1.2 https://sh.rustup.rs -sSf | sh -s -- -y
else
  echo "[=] rustup already installed, skipping."
fi

# brave browser
if ! command -v brave-browser &>/dev/null; then
  curl -fsS https://dl.brave.com/install.sh | sh
else
  echo "[=] Brave already installed, skipping."
fi

greeter_install

echo "[$(date)] First-boot setup complete."
