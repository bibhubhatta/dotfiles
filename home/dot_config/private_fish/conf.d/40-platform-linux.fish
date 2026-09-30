test (uname) = Linux; or exit
status is-interactive; or exit

# Cross-desktop clipboard shim: `pbc` on Linux uses wl-copy in a Wayland session or xclip
# under X11. Wayland is checked first since XWayland sets DISPLAY too.
if set -q WAYLAND_DISPLAY; and type -q wl-copy
    abbr --add pbc wl-copy
else if set -q DISPLAY; and type -q xclip
    abbr --add pbc "xclip -selection clipboard"
end
