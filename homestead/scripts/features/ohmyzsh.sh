#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
command -v zsh >/dev/null || apt-get install -y zsh
repo=https://gitee.com/mirrors/oh-my-zsh.git
home=/home/vagrant
omz=$home/.oh-my-zsh
theme=${theme-robbyrussell}
plugins=${plugins-git}
[[ $theme =~ ^[a-zA-Z0-9_.-]+$ && $plugins =~ ^[a-zA-Z0-9_.\ -]*$ ]] || exit 2
if [[ -d $omz/.git ]]; then
    sudo -Hu vagrant git -C "$omz" remote set-url origin "$repo"
else
    sudo -Hu vagrant git clone --depth 1 "$repo" "$omz"
fi
sudo -Hu vagrant bash -es -- "$theme" "$plugins" <<'BASH'
cd "$HOME"
mkdir -p .homestead-features
cat > .homestead-features/ohmyzsh.zsh <<EOF
export ZSH="\$HOME/.oh-my-zsh"
ZSH_THEME="$1"
plugins=($2)
source "\$ZSH/oh-my-zsh.sh"
EOF
line='. "$HOME/.homestead-features/ohmyzsh.zsh"'
if ! grep -Eq '^[[:space:]]*source[[:space:]].*oh-my-zsh\.sh' .zshrc 2>/dev/null; then
    grep -Fxq "$line" .zshrc 2>/dev/null || printf '\n%s\n' "$line" >> .zshrc
fi
for file in .bash_aliases .profile; do
    line="emulate sh -c 'source ~/$file'"
    grep -Fxq "$line" .zprofile 2>/dev/null || printf '\n%s\n' "$line" >> .zprofile
done
touch .homestead-features/oh-my-zsh
BASH
if [[ $(getent passwd vagrant | cut -d: -f7) != /bin/zsh ]]; then chsh -s /bin/zsh vagrant; fi
