---
description: Check whether a local dev server is already running before starting one (pnpm dev, vite, next dev and similar). Load before starting any dev server.
---

# Dev Servers

Before starting a local dev server (`pnpm dev`, `vite`, `next dev`, etc.), check whether one is already running. A dev server is often already up in another terminal or a previous background shell.

**How to check:**

1. Find the expected port from the project's `package.json` `scripts.dev` and the framework config. Common defaults are 3000, 3001, 4000, 4173, 5173, 5174, 8000 and 8080.
2. List the listening TCP ports and look for it: `ss -tln` on Linux, `lsof -nP -iTCP -sTCP:LISTEN` on macOS.
3. If the port is bound, confirm the server responds: `curl -sS -o /dev/null -w '%{http_code}' http://localhost:<port>`.

Start a new dev server only if nothing is responding on the expected port. If one is already running, tell the user the URL and use it.
