# Homebrew, set up the way `brew shellenv fish` does but without running brew.
# Apple Silicon first, then Intel macOS, then Linuxbrew: /home is an automount
# on macOS, so probing the Linuxbrew prefix there is slow and comes last.
for prefix in /opt/homebrew /usr/local /home/linuxbrew/.linuxbrew
    test -x $prefix/bin/brew; or continue

    set -gx HOMEBREW_PREFIX $prefix
    set -gx HOMEBREW_CELLAR $prefix/Cellar
    # Apple Silicon keeps the repository in the prefix itself.
    if test $prefix = /opt/homebrew
        set -gx HOMEBREW_REPOSITORY $prefix
    else
        set -gx HOMEBREW_REPOSITORY $prefix/Homebrew
    end

    # --move, because a nested login shell inherits a PATH in which macOS's
    # path_helper has already pushed Homebrew behind /usr/bin.
    fish_add_path -gmP $prefix/bin $prefix/sbin

    # man finds Homebrew's pages through PATH. A MANPATH that is set replaces
    # that search unless it has an empty first entry.
    if test -n "$MANPATH[1]"
        set -gx MANPATH '' $MANPATH
    end

    set -q INFOPATH; or set INFOPATH ''
    if not contains -- $prefix/share/info $INFOPATH
        set -gx INFOPATH $prefix/share/info $INFOPATH
    end

    break
end
