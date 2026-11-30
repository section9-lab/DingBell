# DingBell

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Verify](https://github.com/section9-lab/DingBell/actions/workflows/verify.yml/badge.svg)](https://github.com/section9-lab/DingBell/actions/workflows/verify.yml)

AI customer support for ecommerce teams, with a shared TypeScript business core and Pi Durable runtime adapters.

| Target | Agent execution | Business persistence and coordination |
| --- | --- | --- |
| Cloudflare | Official Cloudflare PiHarness and Durable Object alarms | D1, native Durable Objects and Cron |
| Vercel | Official `durable-harness/pi-durable`, World and native queues | Node/SQLite on Vercel Sandbox Drives, one writer per installation |
| Self-managed | Pi Durable with native Node SQLite | Node 24, SQLite and a persistent data volume |

There is no DingBell account, license server or mandatory DingBell service. Vercel persistence uses Vercel's own services and does not require libSQL, Neon or another database provider. A local SQLite file inside a Vercel Function is never used as durable storage. See [deployment and verification](probes/deployment/README.md).

Deployment buttons remain withheld while the final cloud installation and first-owner email checks are in progress. A working dashboard or execution-only probe is not a complete installation check.

## What is shared

Authentication, companies and membership, encrypted store credentials, imported conversations/products/orders, conversation ownership, frozen execution inputs, budget admission and settlement, answer tools and the sender use the same business rules across adapters. The sender preserves the original intent and allows one provider attempt; unknown outcomes are not resent automatically. Historical execution receipts are never replaced with newly created runs.

Knowledge retrieval uses the same SQLite FTS5 trigram index on all three targets, with live publication, company, language and store/product checks. It is keyword/substring retrieval, not semantic search. Two-character terms use a scoped substring fallback; no arbitrary first-500-chunk scan hides later publications. Large asynchronous exports require the separately configured optional object-store adapter. The default synchronous CSV path remains bounded to 5,000 rows and 8 MiB, with a 4 MiB synchronous response cap on Vercel.

Translation and outbound switches default to disabled. Saving a model connection alone does not authorize execution: reviewed prices/limits, a usable explicit budget and a published policy are required. Automatic customer replies require explicit company authorization plus deployment and store send gates. Missing/paused/exhausted budgets never fall back to unlimited credit. Synthetic tests do not establish model answer quality, real Ozon delivery or invoice accuracy. [Acceptance boundaries](docs/03-acceptance.md) and [architecture](docs/02-architecture.md) describe these contracts.

## Run on your own server

Use Node 24.22.x and a persistent, private disk. Run one process against each data directory.

```sh
pnpm install --frozen-lockfile
pnpm run setup:runtimes
pnpm run build:node
cp .dev.vars.example .env.node
node --env-file=.env.node dist/node/server/server.mjs
```

Set `APP_BASE_URL` to the exact public origin and configure independent authentication, installation and credential-encryption secrets. Set `HOST=0.0.0.0` only when exposing the service through your network or HTTPS reverse proxy. The default bind address is loopback. The default data directory is `./data`; preserve the entire directory and back up encryption keys separately.

The standalone build includes its dependencies; the deployed server does not need `node_modules`. A Docker recipe is available at [deploy/node/Dockerfile](deploy/node/Dockerfile). See [installation, secrets and operations](docs/09-self-hosting.md).

### Desktop app

`pnpm run desktop:build:mac` (or `desktop:build:win` / `desktop:build:linux`) wraps the same self-contained Node build in an Electron app that stores data locally and creates the first owner without an email provider. See [desktop app](docs/20-desktop-app.md).

## Cloud deployments

Cloudflare uses `pnpm run build` and `pnpm run deploy:cloudflare`. Provision a D1 database, replace the local-only database placeholder, configure installation secrets, then deploy. The deployment command verifies legacy drain and archives retiring tables before applying migrations and uploading. It also refuses to deploy when a bundled source file is newer than the build, so run `pnpm run build` after every change. Existing historical data requires the explicit `--archive-retired` option after backup and quiescence; do not bypass this helper with direct migrations. `--dry-run` never queries or changes remote data.

Vercel uses the checked-in [vercel.json](vercel.json) and `pnpm run build:vercel`. Configure installation secrets plus `DINGBELL_GATEWAY_SECRET`; the adapter creates its own Drive and private business Sandbox. Native queues handle maintenance when no browser is connected. The Drive allows a single writer; this profile is a persistent Node backend and incurs Sandbox/Drive/queue usage. Preview deployments do not own the production business backend.

First-owner setup runs at `/setup`, requires the installation credential and configured verification email, and resumes the original claim after refresh. Remove `BOOTSTRAP_SECRET` after completing installation. Public registration and raw Agent endpoints stay closed.

Before upgrading an installation that still uses the legacy cloud runtime, pause new execution and reconcile/drain legacy runs. Durable Object migrations v1–v5 and their stored data are preserved; v6 adds Pi storage, and v7 renames the historical v3–v5 archives to neutral `Legacy*Archive` classes without deleting state. Legacy checkpoint formats and in-flight runs are not translated into Pi runs. See [upgrade and rollback](docs/10-upgrade-and-rollback.md).

## Verify

```sh
pnpm run check:platforms
pnpm test
pnpm run test:portable
node --test tests/integration/build.test.ts
pnpm run check:release
```

`pnpm run check` runs these checks from installed root dependencies and installs the isolated runtime toolchains. `pnpm run test:portable` verifies Pi tool termination, native Node business contracts, actual workerd Pi execution, the standalone compiled HTTP artifact and durable object transaction behavior. `pnpm run test:web:portable` runs current-model configuration, text-publication, same-origin message-image and Push/SSE Chromium regressions; `pnpm run test:web:cloudflare-smoke` exercises file import against the compiled Pi Worker; install its browser once with `pnpm exec playwright install chromium`. `pnpm run test:web` additionally includes historical UI scenarios that still require migration to current contracts; it is not a portable release-pass claim. Run `pnpm run lint` for Biome plus ESLint. ESLint uses `@interlace/eslint-devkit` for project-specific, AI-readable rules; source-governance checks also run in the test suite. See [Lint 与规则持续迭代](docs/23-lint-iteration.md).

Cloud probes require explicit `--isolated-cloud`, create uniquely named synthetic-only resources and clean them up. Local logs, state and test credentials are ignored. Instructions and sanitized evidence are in [probes/deployment](probes/deployment/README.md) and [Vercel native storage](probes/vercel-native/README.md).

See [production hardening and remaining boundaries](docs/16-production-hardening.md) for Node guard semantics, financial safety and historical-data recovery limits. The [repository package and runtime boundaries](docs/18-monorepo.md) explain the independently locked targets and their dependency checks.

## Project policies

- [Contributing](CONTRIBUTING.md) — setup, change requirements and required checks
- [Code of conduct](CODE_OF_CONDUCT.md) — community expectations and enforcement
- [Security policy](SECURITY.md) — private reporting, scope and known boundaries
- [Changelog](CHANGELOG.md) — released and unreleased changes

Never include customer content, store credentials, database dumps or production logs in issues, pull requests or screenshots.

## License

DingBell is licensed under [MIT](LICENSE). Dependencies retain their own terms; see [third-party notices](THIRD_PARTY_NOTICES.md) and `pnpm run licenses:inventory` for every target's locked dependency inventory.
