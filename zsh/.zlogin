# BEGIN agy-only mise shim (Plannotator login shell)
if [[ -x "$HOME/.local/share/mise/agy-shim/agy" ]]; then
  path=("$HOME/.local/share/mise/agy-shim" $path)
  export PATH
fi
# END agy-only mise shim
