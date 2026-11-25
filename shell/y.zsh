# Adapted from the yazi docs (MIT): https://yazi-rs.github.io/docs/quick-start#shell-wrapper
# yazi: `y` starts it and leaves the shell in the folder you quit in.
# Source this from ~/.zshrc:  source ~/repos/bye-bye-finder/shell/y.zsh
function y() {
  local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
  command yazi "$@" --cwd-file="$tmp"
  IFS= read -r -d '' cwd < "$tmp"
  [ -n "$cwd" ] && [ "$cwd" != "$PWD" ] && builtin cd -- "$cwd"
  rm -f -- "$tmp"
}
