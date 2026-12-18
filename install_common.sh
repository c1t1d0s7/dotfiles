#!/usr/bin/env bash
# Shared installer used by the OS-specific entry points.
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP=""
DRY=false
GIT_ONLY=false
REPLACE_GIT_RULES=false
GIT_MODE_ARG=""
GIT_WORK_DIRS_ARG=""

# Environment > config file > prompt.
CONF_VARS="GIT_MODE GIT_WORK_DIRS GIT_PERSONAL_ACCOUNT GIT_PERSONAL_NAME GIT_PERSONAL_EMAIL
GIT_ORG_ACCOUNT GIT_ORG_NAME GIT_ORG_EMAIL"

CONF="${DOTFILES_CONF:-$DOTFILES/install.conf}"
CONF_GIVEN=false

# Internal override used by the OS-specific entry points.
PLATFORM="${DOTFILES_INSTALL_TARGET:-}"
INSTALL_COMMAND="${DOTFILES_INSTALL_COMMAND:-installer}"
case "$PLATFORM" in
  macos)
    [[ "$(uname -s)" == Darwin ]] || {
      echo "install_macos.sh is for macOS" >&2
      exit 1
    }
    ;;
  linux)
    [[ "$(uname -s)" == Linux ]] || {
      echo "install_linux.sh is for Linux" >&2
      exit 1
    }
    ;;
  *)
    echo "run install_macos.sh or install_linux.sh" >&2
    exit 2
    ;;
esac

usage() {
  echo "usage: $INSTALL_COMMAND [--dry] [--config FILE] [--git-mode MODE] [--git-work-dirs LIST] [--replace-git-rules] [--git-only | --packages | --groups LIST]"
  echo "  --git-mode none|personal|work|both  (none leaves all Git settings untouched)"
  echo "  --git-work-dirs LIST sets comma-separated work directories (default: ~/git/work/)."
  echo "  Work and both modes create missing work directories."
  echo "  --replace-git-rules permits replacing existing directory rules without prompting."
  echo "  --git-only updates Git settings and identities without installing packages."
  echo "  common is always included. Optional groups: dev,infra,ai,docs"
  echo "  macOS also supports cask,vscode (requires an installed VS Code)."
  echo "  --groups replaces the default selection and implies --packages."
  echo "  default groups: $DEFAULT_BUNDLES"
}

DEFAULT_BUNDLES=dev,infra
if [[ $PLATFORM == macos ]]; then
  DEFAULT_BUNDLES+=,ai,docs,cask,vscode
fi
BUNDLES=$DEFAULT_BUNDLES
AUTO_PACKAGES=${DOTFILES_AUTO_PACKAGES:-false}
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry) DRY=true ;;
    --git-only) GIT_ONLY=true ;;
    --replace-git-rules) REPLACE_GIT_RULES=true ;;
    --git-work-dirs)
      [[ $# -ge 2 && -n $2 && $2 != -* ]] || { usage >&2; exit 2; }
      GIT_WORK_DIRS_ARG=$2; shift ;;
    --git-work-dirs=) usage >&2; exit 2 ;;
    --git-work-dirs=*) GIT_WORK_DIRS_ARG=${1#*=} ;;
    --git-mode)
      [[ $# -ge 2 && -n $2 ]] || { usage >&2; exit 2; }
      GIT_MODE_ARG=$2; shift ;;
    --git-mode=) usage >&2; exit 2 ;;
    --git-mode=*) GIT_MODE_ARG=${1#*=} ;;
    --packages) AUTO_PACKAGES=true ;;
    --groups|--config)
      [[ $# -ge 2 && -n $2 && $2 != -* ]] || { usage >&2; exit 2; }
      if [[ $1 == --groups ]]; then
        BUNDLES=$2; AUTO_PACKAGES=true
      else
        CONF=$2; CONF_GIVEN=true
      fi
      shift ;;
    --groups=*) BUNDLES=${1#*=}; AUTO_PACKAGES=true ;;
    --config=*) CONF=${1#*=}; CONF_GIVEN=true ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
  shift
done

# Validate the full selection before installing system packages or copying files.
if [[ ! $BUNDLES =~ ^[a-z]+(,[a-z]+)*$ ]]; then
  usage >&2
  exit 2
fi
IFS=, read -r -a selected <<< "$BUNDLES"
for group in "${selected[@]}"; do
  case "$group" in
    common|dev|infra|ai|docs) continue ;;
    cask|vscode) if [[ $PLATFORM == macos ]]; then continue; fi ;;
  esac
  echo "Unsupported group on $PLATFORM: $group" >&2
  exit 2
done

has_group() { [[ ",$BUNDLES," == *",$1,"* ]]; }

# The config is sourced as shell code. Existing environment values win.
load_conf() {
  local f="$1" v
  if [[ ! -f "$f" ]]; then
    $CONF_GIVEN && { echo "config file not found: $f" >&2; exit 2; }
    return 0
  fi
  for v in $CONF_VARS; do eval "__env_$v=\"\${$v:-}\""; done
  # shellcheck disable=SC1090
  . "$f"
  for v in $CONF_VARS; do
    eval "[[ -n \"\${__env_$v}\" ]] && $v=\"\${__env_$v}\"" || true
    eval "unset __env_$v"
  done
  CONF_LOADED="$f"
}
CONF_LOADED=""
load_conf "$CONF"

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
case "$CONFIG_HOME/" in
  */../*|*/./*|//*) echo "Invalid XDG_CONFIG_HOME: $CONFIG_HOME" >&2; exit 2 ;;
  /*) CONFIG_HOME=${CONFIG_HOME%/} ;;
  *) echo "XDG_CONFIG_HOME must be an absolute path." >&2; exit 2 ;;
esac
ZSH_CUSTOM_DIR="$CONFIG_HOME/zsh"
OH_MY_POSH_DIR="$CONFIG_HOME/oh-my-posh"
GIT_CONFIG_DIR="$CONFIG_HOME/git"
VSCODE_DIR="$HOME/Library/Application Support/Code/User"

# Format: repository path:destination.
FILES=(
  "zsh/zshenv:$HOME/.zshenv"
  "zsh/zshrc:$HOME/.zshrc"
  "oh-my-posh/config.omp.json:$OH_MY_POSH_DIR/config.omp.json"
)

# Some macOS installations have the application but no code symlink.
find_vscode() {
  local dir
  if command -v code >/dev/null; then return 0; fi
  for dir in /Applications "$HOME/Applications"; do
    dir="$dir/Visual Studio Code.app/Contents/Resources/app/bin"
    if [[ -x "$dir/code" ]]; then
      export PATH="$dir:$PATH"
      return 0
    fi
  done
  return 1
}

setup_packages() {
  local prefix group file
  local -a files=(Brewfile)
  if [[ $PLATFORM == linux ]]; then
    prefix=/home/linuxbrew/.linuxbrew
  else
    prefix=/opt/homebrew
    [[ -x $prefix/bin/brew ]] || prefix=/usr/local
    files+=(brewfiles/Brewfile.macos)
  fi
  if [[ $PLATFORM == macos && -x $prefix/bin/brew ]]; then
    export PATH="$prefix/bin:$prefix/sbin:$PATH"
  fi

  for group in dev infra ai docs cask; do
    if has_group "$group"; then files+=("brewfiles/Brewfile.$group"); fi
  done
  if has_group cask; then
    require_file rex/settings.swift
    require_file rex/dracula.json
    if has_group docs; then files+=(brewfiles/Brewfile.cask-docs); fi
  fi
  if has_group vscode; then
    if find_vscode; then
      files+=(brewfiles/Brewfile.vscode)
      FILES+=(
        "vscode/settings.json:$VSCODE_DIR/settings.json"
        "vscode/keybindings.json:$VSCODE_DIR/keybindings.json"
      )
    else
      echo "  skip: VS Code is not installed (settings and extensions)"
    fi
  fi

  for file in "${files[@]}"; do require_file "$file"; done
  for file in "${FILES[@]}"; do require_file "${file%%:*}"; done
  if [[ $PLATFORM == linux ]]; then
    prepare_linux
    if [[ -x $prefix/bin/brew ]]; then
      export PATH="$prefix/bin:$prefix/sbin:$PATH"
    fi
  fi

  if ! command -v brew >/dev/null && ! $DRY; then
    echo "Homebrew not found. See https://brew.sh" >&2
    if $AUTO_PACKAGES; then return 1; fi
  fi
  for file in "${files[@]}"; do
    if ! $AUTO_PACKAGES; then
      echo "  [manual] brew bundle install --file=$DOTFILES/$file"
    elif $DRY; then
      echo "  [dry] brew bundle install --no-upgrade --file=$DOTFILES/$file"
    else
      echo "  install: $file"
      brew bundle install --no-upgrade --file="$DOTFILES/$file"
    fi
  done
}

setup_rex() {
  has_group cask || return 0
  if [[ ! -d /Applications/Rex.app && ! -d "$HOME/Applications/Rex.app" ]]; then
    if $DRY && $AUTO_PACKAGES; then
      echo "  [dry] configure Rex after installation"
    else
      echo "  skip: Rex is not installed"
    fi
    return 0
  fi
  if $DRY; then
    echo "  [dry] check Rex appearance (Dracula, JetBrainsMono Nerd Font Mono 22pt)"
  else
    /usr/bin/swift "$DOTFILES/rex/settings.swift" --apply
  fi
}

# Keep the original home-relative path, even for identically named files.
stash_existing() {
  local src="$1" dest
  [[ -e $src || -L $src ]] || return 0
  if $DRY; then
    echo "  [dry] move to backup: $src"
    return 0
  fi
  if [[ -z $BACKUP ]]; then
    mkdir -p "$HOME/.dotfiles-backup"
    BACKUP=$(mktemp -d "$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S).XXXXXXXX")
  fi
  case "$src" in
    "$HOME"/*) dest="$BACKUP/${src#"$HOME"/}" ;;
    "$CONFIG_HOME"/*) dest="$BACKUP/xdg-config/${src#"$CONFIG_HOME"/}" ;;
    *) echo "Unexpected backup path: $src" >&2; return 1 ;;
  esac
  # Never write later backups through a directory symlink we just moved.
  if [[ $src == "$ZSH_CUSTOM_DIR" && -L $src ]]; then dest+=.symlink; fi
  if [[ -e $dest || -L $dest ]]; then
    echo "Backup already exists: $dest" >&2
    return 1
  fi
  mkdir -p "${dest%/*}"
  mv "$src" "$dest"
  echo "  backup: $src -> $dest"
}

require_file() {
  if [[ ! -f "$DOTFILES/$1" || ! -r "$DOTFILES/$1" || ! -s "$DOTFILES/$1" ]]; then
    echo "Missing, empty or unreadable required file: $1" >&2
    return 1
  fi
}

copy() {
  local src="$DOTFILES/$1" dst="$2"

  require_file "$1"

  # Replace legacy symlinks even when their contents match.
  if [[ -f "$dst" && ! -L "$dst" ]] && cmp -s "$src" "$dst"; then
    echo "  unchanged: $dst"
    return
  fi

  if $DRY; then
    if [[ -L "$dst" ]]; then
      echo "  [dry] replace symlink with real file: $dst"
    elif [[ -e "$dst" ]]; then
      echo "  [dry] backup and overwrite: $dst   (differs)"
    else
      echo "  [dry] create: $dst"
    fi
    return
  fi

  # Move the destination first so cp never follows a legacy symlink.
  stash_existing "$dst"

  mkdir -p "$(dirname "$dst")"
  cp "$src" "$dst"
  echo "  copy: $dst"
}

FAILED=0   # Compatible with the Bash 3.2 bundled with macOS.

# Clone missing repositories and fast-forward existing ones.
clone_or_pull() {
  local url="$1" dir="$2"
  local name
  name="$(basename "$dir")"

  if $DRY; then
    if [[ -d "$dir/.git" || -f "$dir/.git" ]]; then
      echo "  [dry] update: $name"
    else
      stash_existing "$dir"
      echo "  [dry] clone: $name"
    fi
    return
  fi

  if [[ -d "$dir/.git" || -f "$dir/.git" ]]; then
    if git -C "$dir" pull -q --ff-only 2>/dev/null; then
      echo "  update: $name"
    else
      echo "  skip (local changes or network): $name"
    fi
    return
  fi

  # Replace the target only after a successful clone.
  local tmp
  mkdir -p "${dir%/*}"
  tmp=$(mktemp -d "$dir.tmp.XXXXXXXX")
  if git clone -q --depth=1 "$url" "$tmp"; then
    stash_existing "$dir"
    mv "$tmp" "$dir"
    echo "  clone: $name"
  else
    rm -rf "$tmp"
    echo "  failed: $name (skipped)"
    FAILED=$((FAILED + 1))
  fi
}

ask() {
  local reply=""
  read -r -p "  $1: " reply || return 1
  printf '%s\n' "$reply"
}

ask_until() {
  local prompt="$1" check="$2" value=""
  while :; do
    value="$(ask "$prompt")" || return 1
    "$check" "$value" && break
  done
  printf '%s\n' "$value"
}

is_name()  { [[ $1 =~ [^[:space:]] && $1 != *$'\n'* && $1 != *$'\r'* ]] || { echo "  must not be empty" >&2; false; }; }
is_email() { [[ $1 =~ ^[^@[:space:]\<\>]+@[^@[:space:]\<\>]+\.[^@[:space:]\<\>]+$ ]] || { echo "  not an email address" >&2; false; }; }

# A skipped install must not even migrate existing Git files.
select_git_mode() {
  local default=none answer saved="" choice src
  GIT_MODE=${GIT_MODE_ARG:-${GIT_MODE:-}}
  if [[ -z $GIT_MODE ]]; then
    if [[ -r "$GIT_CONFIG_DIR/identity" ]] && command -v git >/dev/null; then
      saved=$(git config --file "$GIT_CONFIG_DIR/identity" --get dotfiles.mode 2>/dev/null || true)
    fi
    case "$saved" in
      personal|work|both) default=$saved ;;
      *)
        if [[ -n ${GIT_PERSONAL_NAME:-}${GIT_PERSONAL_EMAIL:-} ]]; then default=personal; fi
        if [[ -n ${GIT_ORG_NAME:-}${GIT_ORG_EMAIL:-} ]]; then
          if [[ $default == personal ]]; then default=both; else default=work; fi
        fi ;;
    esac
    if [[ -t 0 ]] && ! $DRY; then
      echo "Choose a Git identity setup."
      echo "  0) Skip (keep existing settings)"
      echo "  1) Personal only (exclude work directories)"
      echo "  2) Work only (in work directories)"
      echo "  3) Both (work in selected directories, personal elsewhere)"
      case "$default" in
        none) choice=0 ;; personal) choice=1 ;; work) choice=2 ;; both) choice=3 ;;
      esac
      while :; do
        answer=$(ask "Choice [$choice]") || { GIT_MODE=none; break; }
        case "${answer:-$default}" in
          0|none) GIT_MODE=none; break ;;
          1|personal) GIT_MODE=personal; break ;;
          2|work) GIT_MODE=work; break ;;
          3|both) GIT_MODE=both; break ;;
          *) echo "  Enter a number from 0 to 3." >&2 ;;
        esac
      done
    else
      GIT_MODE=$default
      if $DRY; then echo "  [dry] Git mode default: $default (interactive install asks)"; fi
    fi
  fi
  case "$GIT_MODE" in
    none) echo "Git settings: skipped (existing files unchanged)" ;;
    personal|work|both)
      for src in git/gitconfig git/identity-work-guard git/gitignore_global; do
        require_file "$src"
      done ;;
    *) echo "Unknown Git mode: $GIT_MODE" >&2; usage >&2; exit 2 ;;
  esac
}

# Collect both requested pairs before changing any Git files. Legacy account
# names are migration hints only. A disabled role is never read or overwritten.
read_identity() {
  local role="$1" account="$2" name="$3" email="$4" src
  local dst="$GIT_CONFIG_DIR/identity-$role"
  local -a candidates=("$dst")
  if [[ $account =~ ^[A-Za-z0-9-]+$ ]]; then
    candidates+=("$GIT_CONFIG_DIR/identity-$account" "$HOME/.gitconfig-$account")
  fi
  if [[ $role == personal ]]; then
    candidates+=("$HOME/.gitconfig-identity")
  fi

  if [[ -z $name && -z $email ]]; then
    for src in "${candidates[@]}"; do
      [[ -f $src ]] || continue
      name=$(git config --file "$src" --get user.name || true)
      email=$(git config --file "$src" --get user.email || true)
      if [[ $src == "$dst" || -n $name || -n $email ]]; then
        if ! is_name "$name" || ! is_email "$email"; then
          echo "Invalid $role identity in $src. Supply both name and email." >&2
          return 1
        fi
        echo "  reuse: $src"
        break
      fi
    done
  fi

  if $DRY && [[ -z $name && -z $email ]]; then
    echo "  [dry] $role name and email required at install time"
    return 0
  fi
  if [[ -t 0 ]] && ! $DRY; then
    local label=Personal
    if [[ $role == work ]]; then label=Work; fi
    [[ -n $name ]] || name=$(ask_until "$label Git name" is_name)
    [[ -n $email ]] || email=$(ask_until "$label Git email" is_email)
  fi
  if ! is_name "$name" || ! is_email "$email"; then
    echo "Incomplete $role Git identity. Supply both name and email." >&2
    return 1
  fi
  if [[ $role == personal ]]; then
    GIT_PERSONAL_NAME=$name; GIT_PERSONAL_EMAIL=$email
  else
    GIT_ORG_NAME=$name; GIT_ORG_EMAIL=$email
  fi
}

write_identity() {
  local dst="$GIT_CONFIG_DIR/identity-$1" name="$2" email="$3" tmp
  if [[ -f $dst && $(git config --file "$dst" --get user.name || true) == "$name" &&
        $(git config --file "$dst" --get user.email || true) == "$email" ]]; then
    echo "  unchanged: $dst"
    return 0
  fi
  tmp=$(mktemp "$dst.XXXXXX")
  git config --file "$tmp" user.name "$name"
  git config --file "$tmp" user.email "$email"
  stash_existing "$dst"
  mv "$tmp" "$dst"
  echo "  create: $dst"
}

# Accept literal directory names only. Git would interpret patterns in gitdir/i.
normalize_work_dirs() {
  local input=$1 dir parent suffix result=""
  local -a entries
  [[ $input != *[[:cntrl:]]* && $input != *, ]] || return 1
  IFS=, read -r -a entries <<< "$input"
  for dir in "${entries[@]}"; do
    dir=${dir#"${dir%%[! ]*}"}
    dir=${dir%"${dir##*[! ]}"}
    case "$dir" in
      '~/'*) dir="$HOME/${dir#\~/}" ;;
      /*) ;;
      *) return 1 ;;
    esac
    case "$dir/" in */./*|*/../*) return 1 ;; esac
    while [[ $dir == *//* ]]; do dir=${dir//\/\//\/}; done
    # Git matches the physical gitdir. Resolve existing parents, even if
    # the requested directory has not been created yet.
    parent=${dir%/}
    suffix=""
    while [[ -n $parent && ! -d $parent ]]; do
      [[ ! -e $parent && ! -L $parent ]] || return 1
      suffix="/${parent##*/}$suffix"
      parent=${parent%/*}
    done
    parent=$(cd -P "${parent:-/}" && pwd -P) || return 1
    dir="${parent%/}$suffix"
    case "$dir" in
      ''|"$HOME"|*'*'*|*'?'*|*'['*|*']'*|*'"'*|*'\'*|*','*|*[[:cntrl:]]*) return 1 ;;
    esac
    if [[ $dir == "$HOME"/* ]]; then dir="~/${dir#"$HOME"/}"; fi
    [[ ,$result, != *",$dir/,"* ]] || continue
    result="${result:+$result,}$dir/"
  done
  [[ -n $result ]] || return 1
  printf '%s\n' "$result"
}

select_work_dirs() {
  local rules="$GIT_CONFIG_DIR/identity" saved="" input interactive=false
  input=${GIT_WORK_DIRS_ARG:-${GIT_WORK_DIRS:-}}
  if [[ -z $input ]]; then
    if [[ -f $rules ]]; then
      # Suggest existing paths, including those from older installer versions.
      saved=$(sed -n 's|^\[includeIf "gitdir/i:\([^"]*\)"\]$|\1|p' "$rules" | paste -sd, -)
    fi
    if [[ -z $saved ]] || ! normalize_work_dirs "$saved" >/dev/null; then saved='~/git/work/'; fi
    if [[ -t 0 ]] && ! $DRY; then interactive=true; fi
  fi
  while :; do
    if $interactive; then
      input=$(ask "Work directories (comma-separated) [$saved]") || { GIT_MODE=none; return 0; }
    fi
    if GIT_WORK_DIRS=$(normalize_work_dirs "${input:-$saved}"); then break; fi
    echo "Enter literal paths starting with ~/ or /, separated by commas. Avoid wildcards and .." >&2
    $interactive || return 2
  done
  echo "Work directories: $GIT_WORK_DIRS"
}

# Only create directories once the selected identities and rules are approved.
create_work_dirs() {
  local dir
  local -a dirs
  IFS=, read -r -a dirs <<< "$GIT_WORK_DIRS"
  for dir in "${dirs[@]}"; do
    if [[ $dir == '~/'* ]]; then dir="$HOME/${dir#\~/}"; fi
    [[ ! -d $dir ]] || continue
    if $DRY; then
      echo "  [dry] create work directory: $dir"
    else
      mkdir -p "$dir"
      echo "  created work directory: $dir"
    fi
  done
}

identity_rules() {
  local dir prefix="${1:-}"
  local -a dirs
  IFS=, read -r -a dirs <<< "$GIT_WORK_DIRS"
  printf '[dotfiles]\n\tmode = %s\n' "$GIT_MODE"
  if [[ $GIT_MODE != work ]]; then
    printf '[include]\n\tpath = %sidentity-personal\n' "$prefix"
  fi
  for dir in "${dirs[@]}"; do
    printf '[includeIf "gitdir/i:%s"]\n' "$dir"
    printf '\tpath = %sidentity-work-guard\n' "$prefix"
    if [[ $GIT_MODE != personal ]]; then
      printf '\tpath = %sidentity-work\n' "$prefix"
    fi
  done
}

# Only the known templates (including the previous absolute paths) can be
# regenerated without asking. A mode change alone is safe.
custom_git_rules() {
  local file saved includes rules="$GIT_CONFIG_DIR/identity"
  for file in "$HOME/.gitconfig" "$HOME/.gitconfig-identity" "$GIT_CONFIG_DIR/config"; do
    [[ -f $file ]] || continue
    # An ordinary include can itself contain conditional identity rules.
    command -v git >/dev/null || return 0
    includes=$(git config --file "$file" --no-includes --get-regexp '^include(if\..*)?\.path$' 2>/dev/null) || {
      [[ $? == 1 ]] || return 0
    }
    [[ -n $includes ]] || continue
    if [[ $file == "$GIT_CONFIG_DIR/config" && $includes == 'include.path identity' ]]; then continue; fi
    return 0
  done
  [[ -e $rules || -L $rules ]] || return 1
  [[ -f $rules && ! -L $rules ]] || return 0
  saved=$(git config --file "$rules" --get dotfiles.mode 2>/dev/null || true)
  case "$saved" in personal|work|both) ;; *) return 0 ;; esac
  if GIT_MODE=$saved identity_rules | cmp -s - "$rules"; then return 1; fi
  if [[ $GIT_WORK_DIRS == '~/git/work/' && $GIT_CONFIG_DIR == "$HOME/.config/git" ]] &&
     GIT_MODE=$saved identity_rules '~/.config/git/' | cmp -s - "$rules"; then return 1; fi
  return 0
}

protect_git_rules() {
  [[ $GIT_MODE != none ]] || return 0
  if [[ -n ${GIT_CONFIG_GLOBAL:-} ]]; then
    echo "Git settings: skipped (GIT_CONFIG_GLOBAL overrides the Git config)" >&2
    GIT_MODE=none
    return 0
  fi
  select_work_dirs
  [[ $GIT_MODE != none ]] || return 0
  if ! $REPLACE_GIT_RULES && custom_git_rules; then
    echo "Replacing your Git rules may apply your personal identity to repositories outside the selected work directories." >&2
    local reply=""
    if [[ -t 0 ]] && ! $DRY; then
      reply=$(ask "Back up and replace the existing Git rules? [y/N]") || reply=""
    fi
    case "$reply" in
      y|Y|yes|YES) ;;
      *) GIT_MODE=none
         echo "Git settings: skipped (custom rules preserved; use --replace-git-rules to migrate)" ;;
    esac
  fi
}

# Finish all Git prompts before installing packages or fetching plugins.
collect_git_settings() {
  select_git_mode
  protect_git_rules
  [[ $GIT_MODE != none ]] || return 0
  if [[ $GIT_MODE != work ]]; then
    read_identity personal "${GIT_PERSONAL_ACCOUNT:-}" "${GIT_PERSONAL_NAME:-}" "${GIT_PERSONAL_EMAIL:-}"
  fi
  if [[ $GIT_MODE != personal ]]; then
    read_identity work "${GIT_ORG_ACCOUNT:-}" "${GIT_ORG_NAME:-}" "${GIT_ORG_EMAIL:-}"
  fi
  echo "Git settings: $GIT_MODE"
}

# A fresh Linux installation may only have Git after package installation.
apply_git_settings() {
  [[ $GIT_MODE != none ]] || return 0
  local f rules="$GIT_CONFIG_DIR/identity" tmp
  if [[ $GIT_MODE != personal ]]; then create_work_dirs; fi
  if ! $DRY; then
    mkdir -p "$GIT_CONFIG_DIR"
    if [[ $GIT_MODE != work ]]; then write_identity personal "$GIT_PERSONAL_NAME" "$GIT_PERSONAL_EMAIL"; fi
    if [[ $GIT_MODE != personal ]]; then write_identity work "$GIT_ORG_NAME" "$GIT_ORG_EMAIL"; fi
  fi
  copy git/identity-work-guard "$GIT_CONFIG_DIR/identity-work-guard"
  if [[ -f $rules && ! -L $rules ]] && identity_rules | cmp -s - "$rules"; then
    echo "  unchanged: $rules"
  elif $DRY; then
    echo "  [dry] configure: $rules"
  else
    tmp=$(mktemp "$rules.XXXXXX")
    identity_rules > "$tmp"
    stash_existing "$rules"
    mv "$tmp" "$rules"
  fi
  copy git/gitconfig "$GIT_CONFIG_DIR/config"
  copy git/gitignore_global "$GIT_CONFIG_DIR/ignore"

  # Retire only the previous installer's helpers after replacing its config.
  for f in "$GIT_CONFIG_DIR/check-work-identity" "$GIT_CONFIG_DIR/work-hooks"; do
    if [[ -f $f ]] && grep -q '^# Git 2\.54+ ' "$f"; then stash_existing "$f"; fi
  done
  for f in "$HOME/.gitconfig" "$HOME/.gitignore_global" "$HOME/.gitconfig-identity"; do
    stash_existing "$f"
  done
}

echo "dotfiles: $DOTFILES"
echo "platform: $PLATFORM"
[[ -n "$CONF_LOADED" ]] && echo "config:   $CONF_LOADED"
$DRY && echo "(dry run — no changes)"
echo

collect_git_settings

if $GIT_ONLY; then
  apply_git_settings
  [[ ! -d "$BACKUP" ]] || echo "backups: $BACKUP"
  exit 0
fi

echo "packages:"
setup_packages
echo

# Replace the old ZSH_CUSTOM symlink with a real directory.
if [[ -L "$ZSH_CUSTOM_DIR" ]]; then
  echo "\$ZSH_CUSTOM cleanup:"
  if $DRY; then
    echo "  [dry] replace symlink with real directory: $ZSH_CUSTOM_DIR"
  else
    OLD_CUSTOM="$(cd "$ZSH_CUSTOM_DIR" 2>/dev/null && pwd -P || true)"
    stash_existing "$ZSH_CUSTOM_DIR"
    mkdir -p "$ZSH_CUSTOM_DIR"
    for sub in plugins themes; do
      if [[ -n $OLD_CUSTOM && -d "$OLD_CUSTOM/$sub" ]]; then
        cp -Rp "$OLD_CUSTOM/$sub" "$ZSH_CUSTOM_DIR/$sub"
        echo "  copy: $OLD_CUSTOM/$sub -> $ZSH_CUSTOM_DIR/$sub"
      fi
    done
    echo "  replaced symlink with real directory: $ZSH_CUSTOM_DIR"
  fi
  echo
fi
$DRY || mkdir -p "$ZSH_CUSTOM_DIR"

# Install Oh My Zsh at the path used by .zshrc.
echo "oh-my-zsh:"
clone_or_pull "https://github.com/ohmyzsh/ohmyzsh.git" "$HOME/.oh-my-zsh"
echo

# Format: repository URL|destination.
REPOS=(
  "https://github.com/zsh-users/zsh-autosuggestions.git|$ZSH_CUSTOM_DIR/plugins/zsh-autosuggestions"
  "https://github.com/zsh-users/zsh-completions.git|$ZSH_CUSTOM_DIR/plugins/zsh-completions"
  "https://github.com/zsh-users/zsh-syntax-highlighting.git|$ZSH_CUSTOM_DIR/plugins/zsh-syntax-highlighting"
)

echo "zsh plugins ($ZSH_CUSTOM_DIR):"
for entry in "${REPOS[@]}"; do
  clone_or_pull "${entry%%|*}" "${entry#*|}"
done
echo

echo "config files:"
apply_git_settings
setup_rex
for entry in "${FILES[@]}"; do
  copy "${entry%%:*}" "${entry#*:}"
done

# Copy every managed custom zsh file.
for src in "$DOTFILES"/zsh/custom/*.zsh; do
  [[ -e "$src" ]] || continue
  copy "zsh/custom/$(basename "$src")" "$ZSH_CUSTOM_DIR/$(basename "$src")"
done

# Warn about stale copied files.
for dst in "$ZSH_CUSTOM_DIR"/*.zsh; do
  [[ -e "$dst" ]] || continue
  if [[ ! -f "$DOTFILES/zsh/custom/$(basename "$dst")" ]]; then
    echo "  note: $dst is not in the repo (delete it if you removed it)"
  fi
done

echo
[[ -d "$BACKUP" ]] && echo "backups: $BACKUP"

if ! $DRY && (( FAILED > 0 )); then
  echo
  echo "Failed to fetch $FAILED repo(s). Config files were copied,"
  echo "so check your network and run $INSTALL_COMMAND again."
  exit 1
fi

if [[ $PLATFORM == linux ]]; then configure_login_shell; fi
echo "Done. Open a new shell to verify: exec zsh"
exit 0
