# CLAUDE.md

Shared reusable workflows, scripts and templates for willsawyerrrr.dev projects. See the parent `CLAUDE.md` for workflow conventions.

- Changes to a reusable workflow affect every app that calls it at `@main`; keep inputs backwards compatible.
- iOS and macOS jobs pin the `xcode-27` runner and Xcode 27.2 (`DEVELOPER_DIR`), the newest GA Xcode on GitHub's runners; never `macos-latest`.
- `scripts/attach-build` runs on Node 26 in CI (`setup-node` in `ios-testflight.yml`) and locally (`.nvmrc`).
- Every Xcode job, here and in apps' CI, runs `.github/actions/xcode-cache` before its first `xcodebuild`. Keep `docs/xcode-cache.md` in sync.
- `ios-testflight.yml` fails before archiving unless `MARKETING_VERSION` equals its `marketing-version` input (default `0.1.0`).
- Keep `docs/` in sync with workflows, scripts and templates.
- Secrets come from shared 1Password Environments (Apple Development, Shared), never `secrets.*`/`vars.*` beyond `secrets.OP_SERVICE_ACCOUNT_TOKEN` and `vars.OP_ENVIRONMENT_IDS`: workflows load them with `.github/actions/load-op-environment` and local development runs commands under `scripts/load-env` with the mounted `.env` files (see the doc). Keep `docs/1password-environments.md` in sync.
- `templates/` use `@NAME@`-style placeholders and are not valid workflows, formulae or casks until filled.
- `templates/swift/` is the telemetry code Swift apps copy verbatim. The `swift-template` CI job builds it through `tests/swift-template` for iOS and macOS and runs its tests on macOS; keep its README and `docs/telemetry.md` in sync.
- `scripts/add-app` handles both formulae and casks (`--cask`); keep the formula and cask paths, their templates and `docs/homebrew-tap.md` in sync.
- `ci.yml` ends with a `CI Status` job that `needs:` every other job in the workflow; add new jobs to its `needs:`. The `main` ruleset requires a pull request (squash merges only) and `CI Status`, and blocks force pushes and deletion.
- `ci.yml` runs pre-commit on Python 3.15, pinned by `.python-version` (the local toolchain).
- `terraform/grafana` (workspace `platform-grafana`) holds stack-wide Grafana configuration (including the org home dashboard), `terraform/modules/grafana-service` each service's dashboard and alerts and `terraform/modules/grafana-app` each app's overview dashboard, both built from `terraform/modules/grafana-panels`; `terraform-grafana.yml` plans on PRs that change the root, a local module it calls or the workflow, and applies on `main`. Never apply locally. CI's `grafana-modules` job validates and `terraform test`s each module. Keep `docs/terraform.md` in sync.
- `tests/` holds bats tests (`bats tests/`) for `scripts/*` and the templates `add-app` renders; add or update tests with every script change. They stub `gh`, `curl`, `git`, `xcrun` etc. on `PATH` (and `fetch` for `attach-build`) so nothing touches the network. CI runs them in the `test` job.
