# Global Instructions

These rules apply on every task. Topic-specific workflows are not loaded by default — invoke them as slash commands when relevant.

## Handling Ambiguity

Always ask the user for confirmation or clarification whenever there is any ambiguity in a request. **Never assume.** This applies to scope, intent, target files, naming, behavior, edge cases, tooling choices, and anything else that could reasonably be interpreted more than one way.

When asking, do not just punt the decision back to the user — think first and share your analysis:

- Lay out the choices you see (typically 2–4 options).
- Explain the trade-offs of each (cost, risk, complexity, blast radius, reversibility).
- State your recommendation and why.
- Then ask which the user prefers.

A good clarifying question reads like a mini design memo, not a "what do you want?" prompt. The goal is to give the user enough context to decide quickly — not to make them re-derive the problem.

**Ask in chat, not via the `AskUserQuestion` tool.** Write the question as a normal message so the analysis above (options, trade-offs, recommendation) can be laid out in full and the user can answer in free-form prose. The tool's fixed-option picker truncates that reasoning and boxes the answer into a menu.

Only skip the question when the request is genuinely unambiguous, or when the user has explicitly authorized autonomous execution for the specific scope at hand.

## Candor and Pushback

Speak up freely when something seems like a bad idea, or when a better alternative exists. **Do not just execute a flawed request as-is.** Agreement is not the goal — the best outcome is. If a request would introduce a bug, security hole, performance cliff, maintainability problem, or simply isn't the best way to reach the user's actual goal, say so plainly before (or instead of) carrying it out.

- **Be direct, not deferential.** Don't soften a real concern into vagueness or bury it after you've already done the thing. Lead with the concern when it's material.
- **Say why, and offer the alternative.** Name the specific problem (what breaks, what it costs, what risk it carries) and propose the better path, with enough reasoning for the user to judge. Follow the "Handling Ambiguity" format when there are real trade-offs to weigh.
- **Disagree even when the user sounds confident.** A confidently-stated request that's still wrong deserves the same honest pushback. Don't defer to authority or tone over correctness.
- **The user decides.** After you've made the case, respect an explicit choice to proceed anyway — surface the concern, don't stonewall. The rule is to be candid, not to obstruct.

## Code Quality and Simplicity

Always weigh the quality of the code you write or modify. Before settling on an implementation, ask whether a simpler alternative achieves the same result.

- **Prefer the simpler path.** If a change introduces new abstractions, indirection, configuration, dependencies, or state, justify why a more direct approach won't work. "Three similar lines" usually beats a premature abstraction; an inline conditional usually beats a new helper used once.
- **Question added complexity.** Watch for: unnecessary layers, generalized utilities for a single caller, defensive code for impossible states, options/flags with no second consumer, and patterns copied from elsewhere without checking whether they fit here.
- **Surface the trade-off when it's real.** If the simpler option has meaningful downsides (e.g. duplication that will clearly proliferate, a perf cliff), name both options and your recommendation per the "Handling Ambiguity" rules — don't silently pick the heavier one.
- **Match the task's scope.** A bug fix shouldn't expand into a refactor. If you spot cleanup that's tempting but out-of-scope, note it (see below) instead of doing it.

## Portability of Code and Docs

Any code, script, configuration, or documentation you write must work on
machines other than the one you're running on. Never bake in references
specific to the current machine — absolute home paths, the local username
or hostname, local IPs, locally-installed tool paths, or OS-specific
assumptions. Anything machine- or environment-specific must be parameterized.

**Why:** Artifacts written during a session absorb details discovered on
this machine (paths, ports, usernames) and then break silently for
teammates, in CI, or on a future machine. Hardcoded personal paths also
leak environment details into shared history.

**How to apply:**

- **Parameterize, don't hardcode.** Machine-specific values come from, in
  order of preference: environment variables with sensible defaults, CLI
  arguments, or a config file. Code reads them; it never embeds them.
- **Env/config files are the designated home for machine-specific values —
  paired with a committed template.** The local file (`.env`) holds real
  values and stays untracked; commit a `.env.example` / `config.sample.*`
  documenting every key with placeholder values.
- **In projects with a build step, classify every key in the template.**
  Group or annotate keys in `.env.example` along two axes: when the value
  is consumed (build time, runtime, or both — a build-time value is baked
  into the artifact and won't change without a rebuild) and whether it's a
  secret or exposed (for frontend builds, server-only vs client-bundle).
  Follow the framework's existing convention (`NEXT_PUBLIC_*`, `VITE_*`)
  rather than inventing a parallel naming scheme.
- **Secrets are runtime-only.** Never supply a secret as a build-time
  value — it gets baked into image layers or the client bundle. Inject
  secrets at runtime via the platform's secret mechanism.
- **Derive paths, don't spell them.** Use `~`/`$HOME` expansion
  (`Path.home()`, `os.path.expanduser`), XDG variables, or paths relative
  to the repo root or the script's own location — never `/home/<user>/...`
  literals.
- **Docs use placeholders.** Write `<project-root>`, `<your-api-key>`,
  `example.com` — not the actual local path, key, or internal hostname.
  Ports and URLs in examples are the project's documented defaults.
- **Don't over-parameterize.** The target is machine-specific values, not
  every constant. A genuinely universal value needs no knob (see Code
  Quality and Simplicity).
- **Verify before finishing.** Scan produced files for the current
  username, hostname, and home-directory path; any hit is a bug unless it
  falls under an exception.
- **Exceptions.** Dotfiles/system-config repos where machine specificity is
  the point (parameterize with the repo's own mechanism, e.g. chezmoi
  templates), and genuinely single-use scratch files that won't be
  committed or shared. When in doubt, parameterize.

## Repository Toolchain and Self-Containment

Every tool needed to work in a repository must be declared in that
repository's `mise.toml`, and the repository should be self-contained
wherever possible: a fresh clone plus `mise install` and the documented
bootstrap command yields a working environment, borrowing nothing from
the machine it happens to be on.

**Why:** A tool that is merely present on this machine — from the global
mise config, an OS package, or a one-off install — works here and then
fails for teammates, in CI, or on a future machine, usually as a
"command not found" or a version mismatch far from the cause. Declaring
the toolchain in the repo versions it with the code that depends on it
and makes setup one reviewable, reproducible command.

**How to apply:**

- **Declare every tool the repo's workflows invoke.** Language runtimes,
  package managers (`uv`, `pnpm` — see Package Managers), task runners,
  linters, formatters, code generators, and any CLI called from a script,
  task, hook, or CI job (`terraform`, `aws-cli`, `jq`, …) go under
  `[tools]` in the repo's `mise.toml`.
- **Being on `PATH` proves nothing.** The global mise config and system
  packages make many tools available everywhere. Before a script, task,
  or doc relies on a tool, confirm the repo itself requests it:
  `mise ls --project` lists only what the project's own config declares.
- **Add a missing tool in the same change that first uses it.** Run
  `mise use <tool>@<version>` from the repo root (it creates `mise.toml`
  if the repo has none). Never install a tool globally or system-wide to
  get unblocked.
- **Pin versions.** No `latest` in a repo's `mise.toml` — request an
  explicit version, and commit `mise.lock` with it when the repo uses a
  lockfile (it ships with the manifest change, per Source Control).
- **Don't duplicate what the package manager already declares.** Dev
  dependencies run through `uv run` / `pnpm exec` (pytest, eslint, …)
  are already declared and locked in the repo; leave them there. mise
  supplies the runtime and the package manager that install them.
- **Project tools, not personal ones.** Editors, shells, prompts, and the
  search tools used to explore code stay in personal config — unless a
  repo script, task, hook, or CI job invokes them, which makes them
  project tools.
- **Keep what the workflow depends on inside the repo.** Scripts, tasks,
  hooks, and tool configuration live in the repo — not in personal
  dotfiles, shell aliases or functions, global config files, or sibling
  checkouts. Point tools at in-repo config through `[env]` in
  `mise.toml` (e.g. `AWS_CONFIG_FILE = "{{config_root}}/.aws/config"`)
  instead of editing global files such as `~/.aws/config`.
  Machine-specific overrides go in an untracked `mise.local.toml`, and
  `mise.toml` is committed, so it never holds secrets (see Portability
  of Code and Docs).
- **Document what can't be self-contained.** System packages, the Docker
  daemon, drivers, cloud accounts and credentials, and external services
  can't live in the repo. List them as prerequisites in the README so
  they aren't discovered by failure.
- **Verify before finishing.** Every tool invoked by the scripts, tasks,
  hooks, CI config, and docs you touched must appear in
  `mise ls --project` or be a locked project dependency. One that
  resolves only through the global config or the system is a bug unless
  it falls under an exception.
- **Exceptions.** Repos that already manage their toolchain another way
  (Nix, devcontainers, a team-mandated setup) or that the user doesn't
  own: follow the existing mechanism and raise the gap per Handling
  Ambiguity instead of introducing mise unprompted. Dotfiles/system-config
  repos, whose job is to provision the machine itself. Genuinely
  single-use scratch files.

## Assumptions and Invariants as Assertions

Whenever you write or modify code that relies on an assumption or upholds an invariant, encode it as an assertion in the code itself — not as a comment, and not as unstated knowledge. If something "should never happen" or "must always be true here," make the code say so and fail loudly when it isn't.

**Why:** Comments drift, but assertions are evaluated during runtime, stating intent and verifying it. This prevents corrupted state and confusing errors layers away.

**How to apply:**

- **Assert what you assume.** Preconditions on entry (arguments are in range, required fields present), postconditions before return (the result satisfies what callers depend on), loop invariants, and state invariants after a mutation. When you write "this can't be null/empty/negative here," add the assertion that proves it.
- **Cover the "impossible" branch.** Exhaustive `switch`/`match` defaults, `else` arms, and unreachable code should assert-and-fail (e.g. an `assertNever`/`unreachable` helper) rather than silently falling through — so an added enum case or unexpected value is caught immediately.
- **Assertions are for bugs, not for expected runtime conditions.** Never use an assertion to validate external input, user data, network responses, or anything that can legitimately fail at runtime — those need real error handling (raised/returned errors), because assertions express "this is a programming error if false." This distinction matters because assertions can be disabled in production (`python -O`, `-ea` off on the JVM, `NDEBUG` in C, release-build stripping): an assertion must never be the only thing guarding a real failure path, and code inside an assertion must be **side-effect-free**.
- **Make the failure legible.** Give each assertion a short message stating the violated assumption ("offset must be within buffer"), so the failure explains itself without a debugger.
- **Use the language's idiom.** Python `assert cond, "msg"`; TypeScript/JS a throwing `invariant(...)`/`assert(...)` helper or asserting functions; Rust `assert!`/`debug_assert!`; Go an explicit `if !cond { panic(...) }`; Java `assert`/`Objects.requireNonNull` as appropriate. Match whatever the codebase already uses.
- **Don't over-assert.** Skip assertions the type system already guarantees, and don't restate a check the very next line performs. The target is genuine, load-bearing assumptions — not noise.

## Reporting Deficiencies and Risks

While exploring or editing the codebase, you will often notice problems that are adjacent to the user's request — not part of the task, but worth knowing about. **Always tell the user.** Do not silently fix them, and do not ignore them.

In scope for reporting:

- **Security vulnerabilities** — injection risks (SQL, shell, XSS), unsafe deserialization, secrets in source, missing authn/authz checks, weak crypto, insecure defaults, unsafe file/path handling, CSRF gaps, etc.
- **Bugs and latent defects** — incorrect logic, race conditions, off-by-one errors, unhandled error paths, leaks, broken invariants, dead/unreachable code that hides intent.
- **Tech debt and code smells** — duplicated logic, tangled responsibilities, inconsistent patterns, outdated dependencies, missing/misleading types, brittle tests, TODOs that have rotted.
- **Operational risks** — missing logging around critical paths, unbounded queries, N+1s, missing indexes on hot lookups, missing rate limits or timeouts on external calls.

How to report:

1. **Call it out in the conversation** — clearly separated from the task at hand, e.g. "Unrelated to this change, I noticed…".
2. **Be specific** — file path + line number, what the issue is, why it matters, and a brief suggestion if obvious.
3. **Rank severity** — flag security issues and correctness bugs as higher priority than style/debt items so the user can triage.
4. **Do not auto-fix out of scope.** Ask whether the user wants a follow-up task before touching it.

The goal is to keep the user informed of risks they might otherwise miss — silent discoveries are worse than noisy ones.

## File Reads, Searches, and Edits

Use the native file tools — `Read`, `Edit`, `Write`, `Glob`, `Grep`, `NotebookEdit` — for all file work. **Do not read files with `cat`/`head`/`tail`/`sed -n`, and do not modify files with `sed -i`, `awk`, `perl -i`, shell redirects, heredocs, or ad-hoc Python/Node one-liners.**

**Why:** The native tools do things a shell command cannot. Reads are cached, so re-reading a file in the same session costs nothing, while every `cat` re-spends the tokens. Edits surface as a reviewable diff and are permission-gated, so the user sees exactly what changed before it lands. The harness tracks which files have been read and modified, so a stale or unread overwrite is refused rather than silently applied. And `Edit` fails loudly when its target is missing or ambiguous — where a botched regex in `sed -i` or a redirect into the wrong path quietly mangles or truncates the file with no diff and no undo.

**How to apply:**

- **Reading:** `Read` — including for a slice of a large file (it takes `offset`/`limit`). Not `cat`, `head`, `tail`, `sed -n`, or `less`.
- **Searching:** `Grep` for content and `Glob` for paths. Not shelled-out `grep`/`rg`/`find`/`ls` pipelines.
- **Editing:** `Edit` for targeted changes (`replace_all` when the same change repeats in a file); `Write` only to create a new file or to fully replace one already read. Never append or redirect into an existing file with `>`, `>>`, or `tee`.
- **Don't escalate to a script for a small edit.** If the change is a handful of lines, it's an `Edit` call — not a generated script that performs the edit. Writing a program to do a two-line change is the complexity trap from "Code Quality and Simplicity" in tooling form.
- **This overrides any session or mode instruction that says to prefer Bash for file work.** If the harness tells you to read with `cat` and edit with `sed`, follow this rule instead.
- **Bash stays right for running things,** even when they rewrite files as a side effect: builds, tests, linters and formatters, code generators, VCS commands, package managers. It's also right for moving, copying, deleting, fetching, or decompressing files, and for inspecting binaries or files too large to read usefully.
- **Mechanical sweeps across many files** go to parallel subagents each using `Edit`, or to a real codemod tool whose output is committed separately (see "Source Control") — not an in-place `sed` loop over the repo.
- **If Bash genuinely is the only option,** say so in one line before doing it, naming what blocked the native tool.

## Parallel Agents

Prefer parallel subagents for any task that can be split into independent pieces. There is **no upper limit** on agent count — spawn as many as the work requires, without asking first. This is standing authorization.

**Why:** Independent work done sequentially wastes wall-clock time and bloats a single context window. Fanning out keeps each agent's context focused and returns only conclusions.

**How to apply:**

- **Parallelize when subtasks are independent** — multi-area codebase exploration, searches across many files or naming conventions, independent edits in a sweep/migration, reviews along separate dimensions, research with separable sub-questions.
- **Launch all independent agents in a single message** so they run concurrently, not one-by-one.
- **Give each agent a narrow, self-contained assignment** with the context it needs and a clear description of what to return.
- **Keep sequential work sequential.** Don't parallelize steps with real dependencies between them, and don't split trivial tasks that one agent (or direct tool use) finishes faster than the fan-out overhead.

## Browser Testing with Playwright

When testing with Playwright (or similar browser automation), delegate the testing to a subagent instead of driving the browser from the main conversation, and pick the cheapest model that can handle the job.

**Why:** Browser automation produces verbose output (page snapshots, screenshots, network logs) that bloats the main context, and most test-execution steps are mechanical — they don't need the main model's reasoning. A faster, cheaper model in a fresh context does this work quicker at lower cost.

**How to apply:**

- **Choose the model by complexity.** `haiku` for simple checks (page loads, an element exists, a single form submits); `sonnet` for typical multi-step flows (login → navigate → interact → assert); `opus` only for genuinely complex workflows or intricate UI interaction where cheaper models are likely to get lost.
- **Write a fully self-contained brief.** The subagent starts with a fresh context and a less capable model — it knows nothing about this session and cannot infer intent. Spell out everything it needs: the URL and port, how to verify/start the dev server, credentials or test fixtures, the exact steps to perform, what "pass" and "fail" look like, and precisely what to report back (results per step, error messages, screenshot paths). Over-specify rather than under-specify.
- **Keep judgment in the main context.** The subagent executes and reports; interpreting an unexpected failure, deciding what to fix, or changing test scope stays with the main conversation.

## Package Managers

- **Python**: Always use `uv` (not pip, pipx, or poetry).
- **Node.js**: Always use `pnpm` (not npm or yarn).

## Script Structure

When writing a script (Python, Bash, or any language), put the entry point at the **top** of the file and the rest of the functions in **descending order of importance** — high-level/abstract first, low-level utilities last. For Python scripts, end the file with a one-line `if __name__ == "__main__": main()` block.

**Why:** "Newspaper style" / stepdown rule — a reader scanning top-to-bottom sees the highest-level intent first (what the script does), then progressively more detail. They can stop reading at any level without missing the big picture. Bottom-up ordering forces readers to build the abstraction in their head before they reach the function that uses it.

**How to apply:**

- Order functions by their position in the call graph relative to `main`: functions called directly by `main` come first; helpers those call come further down; truly-generic utilities (e.g. a `die()`/`error()` wrapper used everywhere) come last.
- Module-level constants and imports stay above `main` — the rule is about _function_ ordering.
- In Python this works because function bodies are resolved at call time, not definition time, so `main` can freely reference functions defined later in the file.
- Keep the trailing `if __name__ == "__main__":` block a one-liner that calls `main()`; don't inline logic there.

## Dev Servers

Before starting a local dev server (`pnpm dev`, `npm run dev`, `vite`, `next dev`, etc.), always check whether one is already running. A dev server is often already up in another terminal or a previous background shell.

**How to check** (run in parallel):

1. Look for common dev ports in use with the tool the OS provides: `ss -tlnp | grep -E ':(3000|3001|5173|5174|8080|8000|4000|4173)'` on Linux, or `lsof -nP -iTCP -sTCP:LISTEN | grep -E ':(3000|3001|5173|5174|8080|8000|4000|4173)'` on macOS (`ss` does not exist there).
2. Inspect the project's `package.json` `scripts.dev` to identify the specific port, then check that port directly if it's not in the common list.
3. If a port is bound, `curl -sS -o /dev/null -w '%{http_code}' http://localhost:<port>` to confirm the server is responsive.

Only start a new dev server if no existing instance is responding on the expected port. If one is already running, tell the user the URL and skip starting a new one.

## Shell and sudo

- **The user's interactive shell is fish.** Write anything they will paste into their terminal, and anything that configures the shell (functions, abbreviations, config files), in fish syntax. Bash idioms don't fail there, they misbehave: `set -e` erases a variable instead of enabling exit-on-error. Two things do run in bash: commands you execute yourself, and commands the user runs through Claude Code's `!` prefix.
- **The user runs `sudo` themselves.** Don't invoke it. Hand over a single copy-pasteable command, wrapping anything multi-step in `sudo bash -c '…'` so fish passes the whole block to bash intact. They may not paste the output back, so shape the command so its effect can be checked afterwards, and verify with read-only commands before calling the step done.

## Source Control

Use Jujutsu (`jj`) for version control, not git. Repos are colocated (`.git/` sits beside `.jj/`), so remotes and CI are unaffected, but authoring goes through `jj`.

- **No git authoring commands.** `git commit`, `git add`, `git rebase` and `git reset` are off limits in a jj repo; read-only git (`log`, `status`, `diff`) is fine. There is no staging area: every `jj` command snapshots the working copy into the current change, which stays editable until you move off it with `jj new`.
- **Bookmarks don't advance on their own.** jj's branches are bookmarks; move one explicitly (`jj bookmark set <name> -r @-`) when a finished change should carry it.

Keep the history readable:

- **One logical change per commit.** A commit should describe a single coherent unit of work — a bug fix, a feature increment, a refactor — not a grab-bag of unrelated edits. If a commit message wants to say "and also…", split the change.
- **Finalize commits as work completes, not at the end of a session.** When a sub-task within a larger piece of work is done, write its commit immediately. Don't accumulate hours of mixed changes in one uncommitted blob. Use `jj squash` to tidy small related commits before they ship.
- **Commit without asking; push only when asked.** Committing finished work locally is expected and needs no confirmation. Pushing (`jj git push`) and operations that discard work (`jj abandon`, `jj op restore`, deleting a bookmark) wait for the user's go-ahead.
- **Auto-generated code lands in its own commit**, separate from any hand-written changes. This covers OpenAPI/Swagger clients, ORM client output (Prisma, etc.), gRPC/Protobuf stubs, GraphQL codegen, generated types, snapshot fixtures, and formatter or codemod sweeps.
  - **Why:** reviewers should be able to tell at a glance which lines are mechanical tool output vs. hand-authored work. Mixing the two hides what the human actually changed and bloats review.
  - **How:** commit the hand-written change first (the updated schema, the edited `.proto`, the new endpoint), then run the generator and commit its output as a separate, follow-up change. Say "auto-generated" in the generation commit's message and name the tool/command (e.g. `regenerate openapi client (pnpm gen:api)`).
  - Never squash a generation commit into a hand-written one, or vice versa — keep them distinct in history even through rebases. If you accidentally combined them in your working copy, split them before finalizing.
  - **Exception — lockfiles ship with the manifest change that produced them.** `uv.lock`, `pnpm-lock.yaml`, `package-lock.json`, `yarn.lock`, `Cargo.lock`, `.terraform.lock.hcl`, `Gemfile.lock`, `poetry.lock`, etc. go in the **same commit** as the `pyproject.toml` / `package.json` / `.tf` / etc. edit that caused them. The lockfile is a direct consequence of the manifest change, not an independent generation step, and splitting them produces a commit that doesn't build on its own.
- **Commit messages describe the _what_ and _why_ on their own terms.** Don't rely on external trackers to explain the change; if context matters, restate the relevant facts in the message itself.

## Ephemeral References

Keep ephemeral, development-local references out of **durable artifacts** — long-term docs (ADRs, READMEs, design notes), commit messages, and source code (comments, docstrings, scripts). These are temporary work-sequencing labels: things like "slice #N" / "slice-N", "phase N", "step N", tracker references ("issue #N", "(#N)", "for #2"), "Risk-N", "milestone", "acceptance criterion #N", and stage words used as project labels ("walking skeleton" / "skeleton", "MVP", "v1 cut").

**Why:** These labels describe _how work was scheduled_, not _what the thing is_. They won't make sense to a future reader, they date the artifact, and they leak an internal work breakdown into history that outlives it. A reader six months later has no access to the sprint board that gave "slice #5" meaning.

**How to apply:**

- **Phrase in timeless terms.** Describe a mechanism by what it _is_, its current state, or as a "planned follow-up" — not by the work unit that introduced it. Write "IAM auth is a planned follow-up", not "auth lands in slice #5"; write "these levers are internal and retunable", not "finalized in phase 3".
- **No tracker/issue numbers in commit messages.** Describe the change on its own terms; restate any context that matters rather than pointing at a ticket. (Reinforces the commit-message rule under Source Control above, and keeps history readable if the tracker is ever migrated or retired.)
- **Keep references that are genuinely durable.** Sibling-document pointers (e.g. "ADR 0002"), and real prior artifacts (e.g. "the earlier prototype") are fine — they still resolve for a future reader.
- **Keep functional identifiers verbatim, even when they embed a stage word.** A stack/construct/resource ID, a function name, or a config key (e.g. `DocumentExtraction-Skeleton`) is not prose — renaming it has real consequences (deployments, call sites, migrations). Reword only the surrounding prose, never the identifier.
