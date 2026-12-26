source /usr/share/cachyos-zsh-config/cachyos-config.zsh
export PATH="$HOME/.npm-global/bin:$PATH"

#THIS MUST BE AT THE END OF THE FILE FOR SDKMAN TO WORK!!!
export SDKMAN_DIR="$HOME/.sdkman"
[[ -s "$HOME/.sdkman/bin/sdkman-init.sh" ]] && source "$HOME/.sdkman/bin/sdkman-init.sh"

[[ "$TERM_PROGRAM" == "kiro" ]] && . "$(kiro --locate-shell-integration-path zsh)"


# Added by Antigravity CLI installer
export PATH="$HOME/.local/bin:$PATH"
