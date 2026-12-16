# platform

Engineering platform shared by all willsawyerrrr.dev projects.

- [Homebrew tap](docs/homebrew-tap.md): add apps to the tap and release new versions.
- [iOS device deploy](docs/ios-device-deploy.md): keep an app installed on the paired iPhone.
- [iOS TestFlight deploy](docs/ios-testflight.md): ship an app to TestFlight from GitHub Actions.
- [Generate app logos](docs/generate-logo.md): create a logo with Recraft.
- [1Password Environments](docs/1password-environments.md): load CI and local secrets from 1Password.
- [Xcode build cache](docs/xcode-cache.md): reuse Swift packages and build products across Xcode jobs.
- [Telemetry](docs/telemetry.md): export logs and traces to Grafana Cloud.
- [Grafana Terraform](docs/terraform.md): manage Grafana Cloud dashboards, alerts and access policies in code.

## Reusable workflows

Called from apps as `willsawyerrrr/platform/.github/workflows/<name>@main`.

- `release.yml`: tag the next version and publish a GitHub release, optionally building a cask asset and updating the tap.
- `homebrew.yml`: point a tap formula or cask at a release.
- `ios-testflight.yml`: archive an iOS app and upload it to TestFlight.
- `terraform-grafana.yml`: plan and apply a Grafana Terraform root.

## Scripts

- `scripts/add-app`: add an app to the Homebrew tap as a formula, or as a cask with `--cask`, and wire its release workflow.
- `scripts/deploy-to-device`: build and install an iOS app on the paired iPhone.
- `scripts/deploy-main-to-device`: fast-forward an app's `main`, then deploy it.
- `scripts/install-deploy-agent`: schedule `deploy-main-to-device` with launchd.
- `scripts/generate-logo`: generate an app logo with Recraft.

## Templates

`templates/` holds the formula, cask and workflow files `scripts/add-app` and the docs copy into apps and the tap. Placeholders such as `@NAME@` are substituted when used.

`templates/swift/` is the telemetry code Swift apps copy verbatim; see its [README](templates/swift/README.md).

## Tests

`tests/` holds [bats](https://github.com/bats-core/bats-core) tests for the scripts and the templates they render. Network tools are stubbed, so they run offline.

```sh
brew install node openssl jq
npm install -g bats@1.13.0 bats-support@0.3.0 bats-assert@2.2.4
BATS_LIB_PATH="$(npm root -g)" bats tests/
```

CI runs them in the `test` job, which `CI Status` requires.

`tests/swift-template` builds `templates/swift` for iOS and macOS with extension-only APIs and warnings as errors; CI runs it in the `swift-template` job.
