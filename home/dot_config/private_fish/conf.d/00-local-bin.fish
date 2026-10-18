# User-local binaries: mise, uv and pipx tools, and the native Claude
# installer all land here. Sorts before 01-mise, which needs mise on PATH.
fish_add_path -gP "$HOME/.local/bin"
