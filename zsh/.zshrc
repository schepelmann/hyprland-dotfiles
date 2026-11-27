autoload -Uz vcs_info
setopt prompt_subst

zstyle ':vcs_info:*' enable git 
zstyle ':vcs_info:git*' formats " %F{blue}%b%f %m%u%c %a "
zstyle ':vcs_info:*' check-for-changes true 
zstyle ':vcs_info:*' stagedstr ' %F{green}✚%f'
zstyle ':vcs_info:*' unstagedstr ' %F{red}●%f'

export PATH="$HOME/.local/bin:$PATH"

# PROMPT='%B%F{51}%n%f%b:~$'

precmd_conda_info() {
  if [[ -n $CONDA_DEFAULT_ENV ]]; then
    CONDA_ENV="🐍 ($CONDA_DEFAULT_ENV)  "
  # When no conda environment is active, don't show anything
  else
    CONDA_ENV=""
  fi
}

precmd() { 
  vcs_info
  precmd_conda_info
  print -P "Γ %~ %B%F{cyan}$CONDA_ENV%f%b${vcs_info_msg_0_}"
}

PROMPT='↳ %B%(!.#.$)%b '



# Lines configured by zsh-newuser-install
HISTFILE=~/.histfile
HISTSIZE=10000
SAVEHIST=10000
setopt autocd extendedglob
# End of lines configured by zsh-newuser-install
# The following lines were added by compinstall
zstyle :compinstall filename "$HOME/.zshrc"

autoload -Uz compinit
compinit
# End of lines added by compinstall
