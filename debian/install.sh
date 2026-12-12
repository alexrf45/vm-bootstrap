#!/bin/bash

set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
# User whose home gets the dotfiles/config and who joins the docker group.
# Runs as the invoking (non-root) user; falls back to the sudo caller.
TARGET_USER="${SUDO_USER:-$(id -un)}"

echo "============================================"
echo "[$(date)] First-boot setup starting (user=$TARGET_USER)..."
echo "============================================"

base_desktop_install() {
  sudo apt-get install -y \
    lightdm lightdm-gtk-greeter i3-wm i3blocks \
    i3lock i3status dmenu feh man-db flameshot \
    curl wget papirus-icon-theme picom \
    rofi rtkit alsa-utils thermald fonts-anonymous-pro \
    pipewire-audio powerline network-manager-applet xterm xsel speech-dispatcher \
    gvfs openvpn pavucontrol zsh gnupg2 \
    pass paprefs inotify-tools notification-daemon bluez \
    links ffmpeg rsync upx-ucl wget tmux tmuxp unzip \
    gzip p7zip-full rng-tools bash-completion zathura zathura-pdf-poppler poppler-data \
    ueberzug thunar sqlitebrowser sqlite3 python3 python3-pip \
    python3-requests python3-virtualenv pipx remmina \
    terminator alacritty yq ripgrep jq age neovim \
    qemu-guest-agent spice-vdagent
}

directory_setup() {
  mkdir -p "$HOME/.config/alacritty/" \
    "$HOME/.local/bin" \
    "$HOME/.config/pictures" \
    "$HOME/.config/i3" \
    "$HOME/.config/rofi" \
    "$HOME/.ssh" \
    "$HOME/.miniplug/plugins" \
    "$HOME/projects" \
    "$HOME/.docker" \
    "$HOME/.logs" \
    "$HOME/.downloads"
}

font_install() {
  mkdir -p "$HOME/.local/share/fonts/"
  (
    cd "$HOME/.downloads"
    wget -q https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/Iosevka.zip
    wget -q https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/JetBrainsMono.zip
    unzip -o Iosevka.zip -d "$HOME/.local/share/fonts/"
    unzip -o JetBrainsMono.zip -d "$HOME/.local/share/fonts/"
    rm -f Iosevka.zip JetBrainsMono.zip
  )
  fc-cache -f
}

dotfiles_install() {
  rm -f "$HOME/.bashrc" "$HOME/.profile"
  echo ".cfg" >>"$HOME/.gitignore"
  git clone https://github.com/alexrf45/dotfiles.git "$HOME/.cfg"
  /usr/bin/git --git-dir="$HOME/.cfg/.git" --work-tree="$HOME" config --local status.showUntrackedFiles no
  /usr/bin/git --git-dir="$HOME/.cfg/.git" --work-tree="$HOME" checkout -f
}

miniplug_install() {
  curl -sL --create-dirs \
    https://raw.githubusercontent.com/YerinAlexey/miniplug/refs/heads/master/miniplug.zsh \
    -o "$HOME/.miniplug/plugins/miniplug.zsh"
}

tf_install() {
  wget -O- https://apt.releases.hashicorp.com/gpg |
    gpg --dearmor |
    sudo tee /usr/share/keyrings/hashicorp-archive-keyring.gpg >/dev/null
  echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] \
https://apt.releases.hashicorp.com $(. /etc/os-release && echo "${VERSION_CODENAME:-bookworm}") main" |
    sudo tee /etc/apt/sources.list.d/hashicorp.list
  sudo apt-get update
  sudo apt-get install -y terraform
}

neovim_config_install() {
  [ -d "$HOME/.config/nvim" ] && mv "$HOME/.config/nvim" "$HOME/.config/nvim.bak.$$"
  git clone https://github.com/LazyVim/starter "$HOME/.config/nvim"
  rm -rf "$HOME/.config/nvim/.git"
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
    curl -fsSL https://get.docker.com -o /tmp/get-docker.sh
    sh /tmp/get-docker.sh
    rm -f /tmp/get-docker.sh
    sudo usermod -aG docker "$TARGET_USER"
    sudo systemctl enable docker
  else
    echo "[=] Docker already installed, skipping."
  fi
}

sops_install() {
  if ! command -v sops &>/dev/null; then
    SOPS_VERSION=$(curl -s "https://api.github.com/repos/getsops/sops/releases/latest" | grep -Po '"tag_name": "\K[^"]*')
    sudo curl -Lo /usr/local/bin/sops "https://github.com/getsops/sops/releases/download/${SOPS_VERSION}/sops-${SOPS_VERSION}.linux.amd64"
    sudo chmod +x /usr/local/bin/sops
  fi
}

greeter_install() {
  sudo cp lightdm-gtk-greeter.conf /etc/lightdm/lightdm-gtk-greeter.conf
  sudo cp skull.jpg /usr/share/pixmaps/nice.jpg
  sudo systemctl enable lightdm
}

sudo apt-get update
base_desktop_install
directory_setup
font_install
dotfiles_install
miniplug_install
neovim_config_install
aws_install
tf_install
docker_install
sops_install

# rust toolchain (unattended)
curl --proto '=https' --tlsv1.2 https://sh.rustup.rs -sSf | sh -s -- -y

# brave browser
curl -fsS https://dl.brave.com/install.sh | sh

greeter_install

echo "[$(date)] First-boot setup complete."
