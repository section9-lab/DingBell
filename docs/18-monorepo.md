# Repository package and runtime boundaries

This repository currently uses independently locked npm installation roots, not ppnpm workspaces. The root application still owns `src/`, while `packages/agent-runtime`, `deploy/cloudflare`, `deploy/vercel`, and selected probes have separate manifests and lockfiles. This documents the current structure; it is not a claim that a workspace migration is complete.

## Why the runtimes are isolated

The root application uses the pinned Pi AI model catalog, while the three production adapters pin `@earendil-works/chord`, `pi-ai`, and `pi-durable`; `pnpm run check:runtime-dependencies` verifies exact manifest and lockfile versions across those three targets. The legacy cloud SDK, its root dependency graph and its probes were removed on 2026-11-14; there is no separate legacy graph to reconcile.

`deploy/cloudflare/agent-dependencies.ts` and `deploy/vercel/sandbox-dependencies.ts` use their local deployment's public package exports. Application and probe code must not import files through another target's `node_modules`. `pnpm run check:source-boundaries` checks source imports for that specific pattern; it is not a complete architectural dependency-graph checker.

Install runtime roots sequentially with `pnpm run setup:runtimes`. Do not run installs/build commands which execute `pnpm install --frozen-lockfile` concurrently with tests using the same installation directories: `pnpm install --frozen-lockfile` removes and recreates `node_modules`.

## Workspace migration is outstanding

A small local experiment showed that simply adding `packages/agent-runtime` to ppnpm workspaces while retaining its standalone lockfile breaks the current `pnpm install --frozen-lockfile --prefix packages/agent-runtime` installation contract. A proper migration must redesign the lockfile/install topology, package exports and runtime resolution together, then verify Node, compiled workerd, Vercel, clean installation, packaging, licensing and upgrades. Do not replace isolated installs or pin all targets to the root SDK without these checks.

Independent lockfiles remain useful for probes and platform-specific dependencies, but they also require explicit consistency checks and increase installation cost. This repository does not currently have workspace-wide task orchestration, package exports for every internal module, or automated affected-project testing.
