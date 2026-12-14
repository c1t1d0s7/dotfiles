# Loaded automatically from $ZSH_CUSTOM by Oh My Zsh.

# Modern CLI replacements.
(( $+commands[bat] )) && alias cat="bat --style=plain --paging=never"

if (( $+commands[eza] )); then
  # eza uses the first format for other years and the second for this year.
  alias ls="eza --icons=auto --group --time-style=\$'+%Y년 %m월 %d일\n%m월 %d일 %H:%M'"
  alias ll="eza --long --color=always --color-scale --icons --group-directories-first --group --git --time-style=long-iso"
  alias la="eza --long --color=always --color-scale --icons --group-directories-first --group --git --time-style=long-iso --all"
  alias lt="eza --icons --tree"
fi

(( $+commands[htop] )) && alias top="htop"

if (( $+commands[nvim] )); then
  alias vi="nvim"
  alias vim="nvim"
  alias v="nvim"
fi
