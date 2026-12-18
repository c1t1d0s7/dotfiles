#!/usr/bin/env bash
# Exercise backups and clone failures without network or package installations.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-install-test.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home/.config" DOTFILES_CONF="$tmp/no.conf"
export GIT_CONFIG_NOSYSTEM=1
unset GIT_CONFIG_GLOBAL GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_DIR GIT_WORK_TREE
unset GIT_PERSONAL_NAME GIT_PERSONAL_EMAIL GIT_ORG_NAME GIT_ORG_EMAIL
unset GIT_WORK_DIRS GIT_PERSONAL_ACCOUNT GIT_ORG_ACCOUNT DOTFILES_REMOTE_INSTALL
export GIT_MODE=personal GIT_PERSONAL_NAME=Test GIT_PERSONAL_EMAIL=test@example.test
mkdir -p "$tmp/bin"
# Map the four expected remotes to one local repository, and prohibit network transports.
git init -q "$tmp/source"
git -C "$tmp/source" -c user.name=Test -c user.email=test@example.test commit -q --allow-empty -m test
export GIT_ALLOW_PROTOCOL=file GIT_CONFIG_COUNT=4
i=0
for repo in ohmyzsh/ohmyzsh zsh-users/zsh-autosuggestions zsh-users/zsh-completions zsh-users/zsh-syntax-highlighting; do
  export "GIT_CONFIG_KEY_$i=url.file://$tmp/source.insteadOf"
  export "GIT_CONFIG_VALUE_$i=https://github.com/$repo.git"
  i=$((i+1))
done
# Use the macOS config-only path on both platforms.
printf '#!/bin/sh\necho Darwin\n' > "$tmp/bin/uname"
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"
files=(.config/git/config .oh-my-zsh/custom/local.zsh
       .config/zsh/plugins/zsh-completions/local.zsh)
for file in "${files[@]}"; do
  mkdir -p "$HOME/${file%/*}"
  echo "# $file" > "$HOME/$file"
done
# Missing work details must stop a full install before any side effects.
if ./install_macos.sh --git-mode both </dev/null > "$tmp/missing" 2>&1; then
  echo "Expected an incomplete work identity to stop installation" >&2
  exit 1
fi
grep -q 'Incomplete work Git identity' "$tmp/missing"
if grep -q '^packages:' "$tmp/missing"; then exit 1; fi
test ! -e "$HOME/.dotfiles-backup"
test ! -e "$HOME/git/work"
test ! -e "$HOME/.config/git/identity-personal"
test "$(cat "$HOME/.oh-my-zsh/custom/local.zsh")" = '# .oh-my-zsh/custom/local.zsh'

./install_macos.sh --dry </dev/null > "$tmp/dry"
test ! -e "$HOME/.dotfiles-backup"
./install_macos.sh </dev/null > "$tmp/first"
backups=("$HOME"/.dotfiles-backup/*)
test "${#backups[@]}" -eq 1
for file in "${files[@]}"; do
  test "$(cat "${backups[0]}/$file")" = "# $file"
done
echo '# changed' > "$HOME/.config/git/config"
./install_macos.sh </dev/null > "$tmp/second"
backups=("$HOME"/.dotfiles-backup/*)
test "${#backups[@]}" -eq 2

export HOME="$tmp/failure" XDG_CONFIG_HOME="$tmp/failure/.config"
mkdir -p "$HOME/.oh-my-zsh/custom"
echo original > "$HOME/.oh-my-zsh/custom/local.zsh"
if GIT_CONFIG_COUNT=0 ./install_macos.sh </dev/null > "$tmp/fail" 2>&1; then
  echo "Installer should have reported a clone failure" >&2
  exit 1
fi
test "$(cat "$HOME/.oh-my-zsh/custom/local.zsh")" = original
export HOME="$tmp/skip" XDG_CONFIG_HOME="$tmp/skip/.config"
mkdir -p "$XDG_CONFIG_HOME/git"
echo '# keep me' > "$HOME/.gitconfig"
echo '# custom' > "$XDG_CONFIG_HOME/git/config"
./install_macos.sh --git-mode none </dev/null > "$tmp/skip-log"
test -f "$HOME/.zshrc"
test "$(cat "$HOME/.gitconfig")" = '# keep me'
test "$(cat "$XDG_CONFIG_HOME/git/config")" = '# custom'
test ! -e "$XDG_CONFIG_HOME/git/ignore"
test ! -e "$XDG_CONFIG_HOME/git/identity"
export HOME="$tmp/custom" XDG_CONFIG_HOME="$tmp/settings with spaces"
./install_macos.sh --git-mode personal </dev/null > "$tmp/custom-log"
test ! -e "$HOME/.config"
cmp zsh/custom/10-aliases.zsh "$XDG_CONFIG_HOME/zsh/10-aliases.zsh"
cmp oh-my-posh/config.omp.json "$XDG_CONFIG_HOME/oh-my-posh/config.omp.json"
cmp git/gitconfig "$XDG_CONFIG_HOME/git/config"
echo "Installer safety checks passed."
