source /usr/share/cachyos-fish-config/cachyos-config.fish

set -x JAVA_HOME /usr/lib/jvm/java-21-openjdk

# overwrite greeting
# potentially disabling fastfetch
#function fish_greeting
#    # smth smth
#end
#alias hi='sudo pacman -Syu --noconfirm --needed && yay -Syu --noconfirm --needed'
alias up="sudo pacman -Syu --noconfirm && yay -Syu --noconfirm --cleanafter && npm i -g @openai/codex@latest && claude update && agy update"
alias hi="sudo pacman -Syu --noconfirm && yay -Syu --noconfirm"
#alias hi ='sudo -v && sudo pacman -Syu --noconfirm && yay -Syu --noconfirm'

#alias hi='sudo pacman -Syu && yay -Syu'
alias wd="waydroid show-full-ui"


# The next line updates PATH for the Google Cloud SDK.
if [ -f "$HOME/google-cloud-sdk/path.fish.inc" ]; . "$HOME/google-cloud-sdk/path.fish.inc"; end

set -gx SDKMAN_DIR "$HOME/.sdkman"
if test -s "$HOME/.sdkman/bin/sdkman-init.sh"
    # Bass eklentisi yoksa doğrudan Bash üzerinden çalıştırmak için:
    function sdk
        bash -c "source '$HOME/.sdkman/bin/sdkman-init.sh' && sdk $argv"
    end
end

set -Ux MS_HOME $HOME/.sdkman/candidates/maven/current
fish_add_path $MS_HOME/bin

string match -q "$TERM_PROGRAM" "kiro" and . (kiro --locate-shell-integration-path fish)


# Added by Antigravity CLI installer
set -gx PATH "$HOME/.local/bin" $PATH

# Yalın `claude` önce oturum ekranını açar; `claude -c` gibi seçenekli kullanım aynen çalışır.
# Ekranı atlamak için: command claude
function claude --wraps claude
    if test (count $argv) -eq 0; and isatty stdin; and isatty stdout; and command -q oturum; and command -q fzf
        command oturum
    else
        command claude $argv
    end
end
