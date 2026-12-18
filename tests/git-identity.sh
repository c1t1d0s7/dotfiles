#!/usr/bin/env bash
# Exercise Git's directory matching in a disposable home, without network access.
set -euo pipefail
cd "$(dirname "$0")/.."
case "$(uname -s)" in
  Darwin) installer=./install_macos.sh ;;
  Linux) installer=./install_linux.sh ;;
  *) exit 1 ;;
esac
tmp=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-git.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
export HOME="$(cd "$tmp" && pwd -P)/home"
export XDG_CONFIG_HOME="$HOME/.config" DOTFILES_CONF="$tmp/empty.conf"
export GIT_CONFIG_NOSYSTEM=1
unset GIT_CONFIG_GLOBAL GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_DIR GIT_WORK_TREE
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
unset GIT_PERSONAL_NAME GIT_PERSONAL_EMAIL GIT_ORG_NAME GIT_ORG_EMAIL
unset GIT_PERSONAL_ACCOUNT GIT_ORG_ACCOUNT GIT_MODE
mkdir -p "$HOME"
conf="$XDG_CONFIG_HOME/git"

install_git() { "$installer" --git-only "$@" </dev/null > "$tmp/log"; }
must_fail() {
  if "$@" >"$tmp/unexpected" 2>&1; then
    echo "Unexpected success: $*" >&2
    exit 1
  fi
}
check_identity() {
  local repo=$1 account=$2 key actual
  for key in GIT_AUTHOR_IDENT GIT_COMMITTER_IDENT; do
    actual=$(git -C "$repo" var "$key")
    if [[ $actual != "$account <$account@example.test> "* ]]; then
      echo "Unexpected $key for $repo (expected $account)" >&2
      exit 1
    fi
  done
}
commit() { git -C "$1" commit --quiet --allow-empty -m test; }

# No choice supplied on a fresh non-interactive install means no Git changes.
install_git
test ! -e "$conf"
must_fail install_git --git-mode typo
must_fail install_git --git-mode work
test ! -e "$conf"
mkdir -p "$conf"
export GIT_PERSONAL_ACCOUNT=example-user GIT_ORG_ACCOUNT=example-team
for account in "$GIT_PERSONAL_ACCOUNT" "$GIT_ORG_ACCOUNT"; do
  git config --file "$conf/identity-$account" user.name "$account"
  git config --file "$conf/identity-$account" user.email "$account@example.test"
done
install_git --git-mode both --dry
test ! -e "$conf/config"
install_git --git-mode both
install_git
test ! -e "$HOME/.zshrc"
test ! -e "$HOME/.dotfiles-backup"

personal="$HOME/scratch/project"
work="$HOME/git/work/team/project"
direct="$HOME/git/work/project"
other="$HOME/git/work-other/project"
mixed="$HOME/git/WoRk/another-project"
for repo in "$personal" "$work" "$direct" "$other" "$mixed"; do git init -q "$repo"; done
git -C "$personal" remote add origin git@github.com:example-team/project.git
git -C "$work" remote add origin https://github.com/example-user/project.git
check_identity "$personal" example-user
check_identity "$other" example-user
check_identity "$work" example-team
check_identity "$direct" example-team
check_identity "$mixed" example-team
cat > "$work/.git/hooks/prepare-commit-msg" <<'EOF'
#!/bin/sh
touch "$HOME/repository-hook-ran"
EOF
chmod +x "$work/.git/hooks/prepare-commit-msg"
commit "$work"
test -f "$HOME/repository-hook-ran"
commit "$personal"
commit "$direct"

install_git --git-mode=personal
commit "$personal"
must_fail commit "$work"
must_fail commit "$direct"
test -f "$conf/identity-work"
echo 'GIT_MODE=work' > "$DOTFILES_CONF"
install_git
commit "$work"
commit "$direct"
must_fail commit "$personal"
test -f "$conf/identity-personal"
cp -Rp "$conf" "$tmp/before"
echo '# preserve' > "$HOME/.gitconfig"
install_git --git-mode none
diff -r "$tmp/before" "$conf"
test -f "$HOME/.gitconfig"
GIT_MODE=both install_git
test "$(git config --file "$conf/identity" --get dotfiles.mode)" = both
commit "$personal"

# Older directory layouts must survive a normal unattended reinstall, including
# the hook which enforces the old paths. Explicit migration is backed up.
legacy="$HOME/git/old-team/project"
git init -q "$legacy"
sed 's|~/git/work/|~/git/old-team/|g' "$conf/identity" > "$tmp/legacy"
cp "$tmp/legacy" "$conf/identity"
echo '# custom hook' >> "$conf/check-work-identity"
cp -Rp "$conf" "$tmp/old-conf"
check_identity "$legacy" example-team
install_git --git-mode both --dry
grep -q 'custom rules preserved' "$tmp/log"
install_git --git-mode both
diff -r "$tmp/old-conf" "$conf"
check_identity "$legacy" example-team
install_git --git-mode both --replace-git-rules
check_identity "$legacy" example-user
check_identity "$work" example-team
cmp "$conf/check-work-identity" git/check-work-identity
find "$HOME/.dotfiles-backup" -name identity -exec cmp -s "$tmp/legacy" {} \; -print | grep -q .
echo '[includeIf "gitdir:~/other/"]' > "$HOME/.gitconfig"
install_git --git-mode both
test -f "$HOME/.gitconfig"
grep -q 'custom rules preserved' "$tmp/log"
mv "$HOME/.gitconfig" "$tmp/saved-include"

# A custom configuration directory may be outside HOME and contain spaces.
(
  export XDG_CONFIG_HOME="$tmp/external config"
  mkdir -p "$XDG_CONFIG_HOME/git"
  echo '# previous' > "$XDG_CONFIG_HOME/git/config"
  echo '# legacy' > "$HOME/.gitconfig"
  export GIT_PERSONAL_NAME=private GIT_PERSONAL_EMAIL=private@example.test
  export GIT_ORG_NAME=business GIT_ORG_EMAIL=business@example.test
  install_git --git-mode both
  check_identity "$work" business
  check_identity "$personal" private
  cmp git/gitconfig "$XDG_CONFIG_HOME/git/config"
  grep -q '# previous' "$HOME"/.dotfiles-backup/*/xdg-config/git/config
  test ! -e "$HOME/.gitconfig"
  commit "$work"
  if git -C "$work" hook list prepare-commit-msg 2>/dev/null | grep -q dotfiles-work-identity; then
    GIT_COMMITTER_EMAIL=private@example.test must_fail commit "$work"
  fi
  install_git --git-mode both
  grep -q "unchanged: $XDG_CONFIG_HOME/git/identity" "$tmp/log"
  XDG_CONFIG_HOME=relative must_fail install_git --git-mode both
  XDG_CONFIG_HOME="$HOME/../outside" must_fail install_git --git-mode both
)
check_identity "$work" example-team

mv "$conf/identity-work" "$tmp/valid"
must_fail commit "$work"
git config --file "$conf/identity-work" user.name example-team
must_fail install_git --git-mode both
must_fail install_git --git-mode both --dry
if git -C "$work" hook list prepare-commit-msg 2>/dev/null | grep -q dotfiles-work-identity; then
  must_fail commit "$work"
  git config --file "$conf/identity-work" user.email invalid
  must_fail commit "$work"
  mv "$tmp/valid" "$conf/identity-work"
  mv "$conf/identity-work-guard" "$tmp/hidden-guard"
  must_fail commit "$work"
  mv "$tmp/hidden-guard" "$conf/identity-work-guard"
  commit "$work"
fi

# The skip option even works without the Git templates.
partial="$tmp/partial"
mkdir -p "$partial/git"
cp "$installer" install_common.sh "$partial/"
cp git/gitconfig git/gitignore_global git/check-work-identity "$partial/git/"
export HOME="$tmp/new" XDG_CONFIG_HOME="$tmp/new/.config"
mkdir "$HOME"
"$partial/$installer" --git-only --git-mode none </dev/null
must_fail "$partial/$installer" --git-only --git-mode both </dev/null
grep -q 'git/identity-work-guard' "$tmp/unexpected"
test ! -e "$XDG_CONFIG_HOME"
echo "Git identity checks passed."
