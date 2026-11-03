-- Keep only your personal keybinding overrides here. Add new bindings or
-- unbind defaults before replacing them.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- Omarchy's defaults load before this file, so a key it already claims has to
-- be unbound before it can be rebound. The comment on each unbind records what
-- the key does by default.

-- Default: Spotify
hl.unbind("SUPER + SHIFT + M")
o.bind("SUPER + SHIFT + M", "YouTube Music", { webapp = "https://music.youtube.com", focus = true })

-- Default: Signal
hl.unbind("SUPER + SHIFT + G")
o.bind("SUPER + SHIFT + G", "GitHub", { webapp = "https://github.com" })

-- Default: Email (Hey)
hl.unbind("SUPER + SHIFT + E")
o.bind("SUPER + SHIFT + E", "Email", { webapp = "https://mail.google.com" })

-- Default: Grok
hl.unbind("SUPER + SHIFT + ALT + A")
o.bind("SUPER + SHIFT + ALT + A", "Gemini", { webapp = "https://gemini.google.com/app" })

-- Unclaimed by Omarchy's defaults, so no unbind needed.
o.bind("SUPER + SHIFT + L", "Linear", { webapp = "https://linear.app", focus = true })

-- Default: File manager (nautilus)
hl.unbind("SUPER + SHIFT + F")
o.bind("SUPER + SHIFT + F", "File manager", { launch = "kitty --class=org.omarchy.yazi -e yazi" })

-- Default: File manager in the active terminal's directory (nautilus)
hl.unbind("SUPER + ALT + SHIFT + F")
o.bind("SUPER + ALT + SHIFT + F", "File manager (cwd)", { launch = 'kitty --class=org.omarchy.yazi -e yazi "$(omarchy-cmd-terminal-cwd)"' })

-- Unclaimed by Omarchy's defaults, so no unbind needed.
o.bind("SUPER + SHIFT + K", "Google Keep", { webapp = "https://keep.google.com", focus = true })

-- Default: Herdr in the default terminal (ghostty), whose own ctrl+shift
-- chords would swallow the Ghostty-style bindings herdr now uses. Run it in
-- foot instead so ghostty keeps its defaults for general use. The app-id is
-- matched by Omarchy's terminal tag via the org.omarchy.* pattern.
hl.unbind("SUPER + CTRL + RETURN")
o.bind("SUPER + CTRL + RETURN", "Herdr", {
  launch = 'foot --app-id=org.omarchy.herdr --term=foot-extra --working-directory="$(omarchy-cmd-terminal-cwd)" herdr',
})
