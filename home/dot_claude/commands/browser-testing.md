---
description: How to delegate Playwright or other browser-automation testing to a subagent - which model to pick and what the brief must contain. Load before testing a web app in a browser.
---

# Browser Testing with Playwright

When testing with Playwright (or similar browser automation), delegate the testing to a subagent instead of driving the browser from the main conversation, and pick the cheapest model that can handle the job.

**Why:** Browser automation produces verbose output (page snapshots, screenshots, network logs) that bloats the main context, and most test-execution steps are mechanical — they don't need the main model's reasoning. A faster, cheaper model in a fresh context does this work quicker at lower cost.

**How to apply:**

- **Choose the model by complexity.** `haiku` for simple checks (page loads, an element exists, a single form submits); `sonnet` for typical multi-step flows (login → navigate → interact → assert); `opus` only for genuinely complex workflows or intricate UI interaction where cheaper models are likely to get lost.
- **Write a fully self-contained brief.** The subagent starts with a fresh context and a less capable model — it knows nothing about this session and cannot infer intent. Spell out everything it needs: the URL and port, how to verify/start the dev server, credentials or test fixtures, the exact steps to perform, what "pass" and "fail" look like, and precisely what to report back (results per step, error messages, screenshot paths). Over-specify rather than under-specify.
- **Keep judgment in the main context.** The subagent executes and reports; interpreting an unexpected failure, deciding what to fix, or changing test scope stays with the main conversation.
