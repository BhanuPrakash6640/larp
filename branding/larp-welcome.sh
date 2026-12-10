# Shown every time you log in to LARP
if [ -n "$PS1" ]; then
    printf '\033[38;5;141m'
    cat <<'BANNER'
  _        _     ____   ____
 | |      / \   |  _ \ |  _ \
 | |     / _ \  | |_) || |_) |
 | |___ / ___ \ |  _ < |  __/
 |_____/_/   \_\|_| \_\|_|
BANNER
    printf '\033[0m'
    echo " LARP $(. /etc/os-release; echo $VERSION) - the AI builder's OS"
    echo " Kernel: $(uname -r)    User: $USER"
    echo " Type 'larp help' to see LARP commands."
    echo
    PS1='\[\033[38;5;141m\]\u@larp\[\033[0m\]:\[\033[1;36m\]\w\[\033[0m\]\$ '
fi
