#!/usr/bin/env bash
# Linux entry point for Ubuntu, Debian, and Rocky Linux.
set -euo pipefail

SCRIPT_PATH="${BASH_SOURCE[0]:-}"
DOTFILES=""
if [[ -n "$SCRIPT_PATH" ]]; then
  DOTFILES="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
fi
[[ "$(uname -s)" == Linux && -r /etc/os-release ]] || {
  echo "install_linux.sh is for Linux" >&2
  exit 1
}

# shellcheck disable=SC1091
. /etc/os-release
case "${ID:-} ${ID_LIKE:-}" in
  *ubuntu*|*debian*) LINUX_FAMILY=debian ;;
  *rocky*) LINUX_FAMILY=rocky ;;
  *)
    echo "unsupported Linux distribution: ${PRETTY_NAME:-${ID:-unknown}}" >&2
    exit 1
    ;;
esac

if [[ -z "$DOTFILES" || ! -f "$DOTFILES/install_common.sh" ]]; then
  ARCHIVE_URL="https://github.com/c1t1d0s7/dotfiles/archive/refs/heads/main.tar.gz"
  WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-install.XXXXXX")"
  trap 'rm -rf "$WORK_DIR"' EXIT INT TERM

  curl -fsSL "$ARCHIVE_URL" | tar -xz -C "$WORK_DIR"
  SOURCE_DIR="$WORK_DIR/dotfiles-main"
  [[ -f "$SOURCE_DIR/install_linux.sh" ]] || {
    echo "failed to download dotfiles" >&2
    exit 1
  }

  if [[ -t 2 ]]; then
    bash "$SOURCE_DIR/install_linux.sh" "$@" </dev/tty
  else
    bash "$SOURCE_DIR/install_linux.sh" "$@"
  fi
  exit
fi

run_as_root() {
  if $DRY; then
    echo "  [dry] sudo $*"
  elif command -v sudo >/dev/null; then
    sudo "$@"
  else
    echo "sudo is required for this operation" >&2
    exit 1
  fi
}

# Keep the login shell in /etc/shells even if Homebrew is unavailable.
prepare_linux() {
  local package
  local -a packages=(git zsh curl file ca-certificates coreutils less unzip)
  local -a missing=()
  if [[ "$LINUX_FAMILY" == debian ]]; then
    packages+=(build-essential procps)
  else
    packages+=(gcc gcc-c++ make glibc-devel patch procps-ng util-linux-user)
  fi

  for package in "${packages[@]}"; do
    if [[ "$LINUX_FAMILY" == debian ]]; then
      dpkg-query -W -f='${Status}' "$package" 2>/dev/null \
        | grep -q '^install ok installed$' || missing+=("$package")
    else
      rpm -q "$package" >/dev/null 2>&1 || missing+=("$package")
    fi
  done
  if (( ${#missing[@]} )); then
    if [[ "$LINUX_FAMILY" == debian ]]; then
      run_as_root apt-get update
      run_as_root apt-get install -y "${missing[@]}"
    else
      run_as_root dnf install -y "${missing[@]}"
    fi
  fi

  if [[ ! -x /home/linuxbrew/.linuxbrew/bin/brew ]] && ! command -v brew >/dev/null; then
    if $DRY; then
      echo "  [dry] install Homebrew in /home/linuxbrew/.linuxbrew"
    else
      local installer
      installer=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)
      /bin/bash -c "$installer"
    fi
  fi
}

configure_login_shell() {
  local target_user zsh_bin current_shell reply=""
  target_user="$(id -un)"
  zsh_bin=/usr/bin/zsh
  [[ ! -x /bin/zsh || -x $zsh_bin ]] || zsh_bin=/bin/zsh

  if ! $DRY && [[ ! -x "$zsh_bin" ]]; then
    echo "zsh was not found; the login shell was not changed" >&2
    return 1
  fi

  current_shell="$(getent passwd "$target_user" 2>/dev/null | awk -F: '{print $7}' || true)"
  if [[ "$current_shell" == "$zsh_bin" || "$current_shell" -ef "$zsh_bin" ]]; then
    echo "login shell: $zsh_bin"
    return 0
  fi

  if $DRY; then
    echo "[dry] ask to change the login shell for $target_user to $zsh_bin"
    return 0
  fi

  if [[ ! -r /etc/shells ]] || ! grep -Fxq "$zsh_bin" /etc/shells; then
    echo "$zsh_bin is not listed in /etc/shells; the login shell was not changed" >&2
    return 1
  fi

  if ! command -v chsh >/dev/null; then
    echo "chsh was not found; the login shell was not changed" >&2
    return 1
  fi

  if [[ ! -t 0 ]]; then
    echo "Run this yourself to make zsh your login shell:"
    echo "  sudo chsh -s $zsh_bin $target_user"
    return 0
  fi

  if ! read -r -p "Make $zsh_bin the login shell for $target_user? [Y/n] " reply; then
    echo "login shell unchanged"
    return 0
  fi
  case "$reply" in
    ""|[Yy]*)
      run_as_root chsh -s "$zsh_bin" "$target_user"
      echo "login shell changed to $zsh_bin; log out and back in to apply"
      ;;
    *)
      echo "login shell unchanged"
      ;;
  esac
}

case "$(uname -m)" in
  x86_64|aarch64|arm64) ;;
  *) echo "Homebrew requires 64-bit ARM or x86_64 Linux" >&2; exit 1 ;;
esac
if (( EUID == 0 )); then
  echo "Run as your regular user. Only system packages and chsh use sudo." >&2
  exit 1
fi

DOTFILES_INSTALL_TARGET=linux
DOTFILES_INSTALL_COMMAND=./install_linux.sh
DOTFILES_AUTO_PACKAGES=true
# shellcheck source=install_common.sh
source "$DOTFILES/install_common.sh"
