#!/usr/bin/env python3
"""PreToolUse guard for the shell commands Claude Code runs.

Claude Code pipes the pending tool call to this script as JSON. When the
command breaks a standing rule from the global instructions, the script exits
with status 2 and explains why on stderr, which Claude Code hands to the model
instead of running the command.

Rules:
- git authoring commands (commit, add, rebase, reset) inside a Jujutsu
  repository: authoring goes through jj.
- npm, npx, yarn, pip, pipx and poetry: Node tooling goes through pnpm and
  Python tooling through uv, except in a repository that already commits the
  other manager's lockfile.
- sudo: the user runs privileged commands themselves.

A rule looks only at command position: the first word of each simple command,
once quotes are resolved. `rg "git commit"` passes; `cd repo && git commit` is
caught. This is a guard against habit, not a sandbox. It does not look inside
`sh -c '...'` strings or shell variables, it reads a heredoc body as if it were
commands, and it lets through any command the parser cannot read.
"""

import json
import os
import re
import shlex
import sys
from pathlib import Path

DENY = 2  # the exit status Claude Code treats as "block, and show stderr to the model"
SEPARATORS = ";&|()`\n"  # characters that end one simple command and start the next
GIT_AUTHORING = {"commit", "add", "rebase", "reset"}
GIT_OPTIONS_TAKING_A_VALUE = {
    "-C",
    "-c",
    "--git-dir",
    "--work-tree",
    "--namespace",
    "--exec-path",
}
# Replaced package managers: what to use instead, and the lockfile whose presence
# shows that a repository already depends on the replaced one.
REPLACED_PACKAGE_MANAGERS = {
    "npm": ("pnpm", "package-lock.json"),
    "npx": ("pnpm dlx", "package-lock.json"),
    "yarn": ("pnpm", "yarn.lock"),
    "pip": ("uv pip", None),
    "pip3": ("uv pip", None),
    "pipx": ("uv tool or uvx", None),
    "poetry": ("uv", "poetry.lock"),
}


def main():
    call = json.load(sys.stdin)
    command = call.get("tool_input", {}).get("command") or ""
    start = Path(call.get("cwd") or os.getcwd())
    for words, directory in simple_commands(command, start):
        reason = violation(words, directory)
        if reason:
            print(reason, file=sys.stderr)
            sys.exit(DENY)


def simple_commands(command, start):
    """Yield (words, directory) for each simple command, following `cd` as it goes."""
    directory = start
    for words in split_on_separators(tokenize(command)):
        while words and is_assignment(words[0]):
            words = words[1:]
        if not words:
            continue
        if words[0] == "cd" and len(words) > 1:
            directory = resolve(directory, words[1])
            continue
        yield words, directory


def violation(words, directory):
    """Return why this simple command is blocked, or None when it may run."""
    assert words, "a simple command has at least one word"
    program, arguments = os.path.basename(words[0]), words[1:]
    if program == "sudo":
        return (
            "Blocked: 'sudo'. The user runs privileged commands themselves. Give them one copy-pasteable command, "
            "with multi-step work wrapped in sudo bash -c '...' so their fish shell passes it to bash intact, "
            "then verify the result with read-only checks."
        )
    if program == "git":
        return git_violation(arguments, directory)
    if program.startswith("python") and arguments[:2] == ["-m", "pip"]:
        program = "pip"
    if program in REPLACED_PACKAGE_MANAGERS:
        return package_manager_violation(program, directory)
    return None


def git_violation(arguments, directory):
    subcommand, directory = git_subcommand(arguments, directory)
    if subcommand in GIT_AUTHORING and inside_jj_repo(directory):
        return (
            f"Blocked: 'git {subcommand}' in a Jujutsu repository ({directory}). Author through jj instead: "
            "'jj commit' or 'jj describe' to record, 'jj squash' or 'jj split' to reshape, 'jj rebase' to move, "
            "'jj restore' to discard. jj has no staging area, so nothing replaces 'git add'. "
            "Read-only git commands are fine."
        )
    return None


def git_subcommand(arguments, directory):
    """Return git's subcommand and the directory it runs in, honouring global options such as -C."""
    remaining = list(arguments)
    while remaining and remaining[0].startswith("-"):
        option = remaining.pop(0)
        if option in GIT_OPTIONS_TAKING_A_VALUE and remaining:
            value = remaining.pop(0)
            if option == "-C":
                directory = resolve(directory, value)
    return (remaining[0] if remaining else None), directory


def inside_jj_repo(directory):
    return any((folder / ".jj").is_dir() for folder in (directory, *directory.parents))


def package_manager_violation(program, directory):
    replacement, lockfile = REPLACED_PACKAGE_MANAGERS[program]
    if lockfile and repository_has(directory, lockfile):
        return None
    reason = f"Blocked: '{program}'. Use '{replacement}': Node tooling goes through pnpm and Python tooling through uv."
    if lockfile:
        reason += f" The guard lets '{program}' through in a repository that already commits {lockfile}."
    return reason


def repository_has(directory, filename):
    """True when `filename` is in `directory` or an ancestor, looking no higher than the repository root."""
    for folder in (directory, *directory.parents):
        if (folder / filename).exists():
            return True
        if (folder / ".git").exists() or (folder / ".jj").exists():
            return False
    return False


def tokenize(command):
    """Split a command line into shell words, with each run of separator characters as its own token."""
    lexer = shlex.shlex(command, posix=True, punctuation_chars=SEPARATORS)
    lexer.whitespace = (
        " \t\r"  # a newline separates commands, so it must not vanish as whitespace
    )
    lexer.whitespace_split = True
    try:
        return list(lexer)
    except ValueError:  # unbalanced quotes: unreadable, so not judged
        return []


def split_on_separators(tokens):
    words = []
    for token in tokens:
        if token and set(token) <= set(SEPARATORS):
            yield words
            words = []
        else:
            words.append(token)
    yield words


def is_assignment(word):
    return re.match(r"[A-Za-z_][A-Za-z0-9_]*=", word) is not None


def resolve(directory, target):
    return Path(os.path.normpath(directory / os.path.expanduser(target)))


if __name__ == "__main__":
    main()
