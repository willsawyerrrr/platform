# 1Password Environments

Secrets for CI and local development live in a [1Password Environment](https://developer.1password.com/docs/environments/); nothing is stored as a GitHub secret except the service account token that unlocks it.

## CI

Reusable workflows load the Environments with the composite action `.github/actions/load-op-environment`, which authenticates the 1Password CLI with a [service account](https://developer.1password.com/docs/service-accounts/) and runs `op run --environment` (macOS and Linux runners only). Every variable the Environments define is masked and exported to later steps in the job. The token itself is not exported.

```yaml
- uses: willsawyerrrr/platform/.github/actions/load-op-environment@main
  with:
    service-account-token: ${{ secrets.OP_SERVICE_ACCOUNT_TOKEN }}
    environments: ${{ vars.OP_ENVIRONMENT_IDS }}
```

`environments` is a whitespace-separated list of Environment IDs: shared Environments first, the project's own last. When several Environments define the same variable, the last one listed wins.

Shared Environments:

- Apple Development (`b5zkkwxuutlttwbrv5xhgojye4`): `DEVELOPMENT_TEAM`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `DEVELOPER_ID_P12`, `DEVELOPER_ID_P12_PASSWORD`, `NOTARY_KEY`, `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID`.
- Shared (`3i642eynjpsx2uctyqlexobgge`): `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PAT`, `GITHUB_TOKEN`, `LINEAR_API_KEY`, `VERCEL_TOKEN`, `RECRAFT_API_KEY`, `RESEND_API_KEY`, `DIGITALOCEAN_TOKEN`, `HF_TOKEN`, `TAP_DEPLOY_KEY`, `TF_TOKEN_app_terraform_io` (HCP Terraform `owners` team token), `GRAFANA_AUTH` and `GRAFANA_CLOUD_ACCESS_POLICY_TOKEN` ([Grafana Terraform](terraform.md)), and the Grafana Cloud OTLP gateway variables `OTEL_EXPORTER_OTLP_ENDPOINT`, `OTEL_EXPORTER_OTLP_HEADERS` (Basic auth with a Cloud Access Policy token scoped `logs:write`, `traces:write`, `metrics:write`) and `OTEL_EXPORTER_OTLP_PROTOCOL` ([Telemetry](telemetry.md)).

Per calling repo:

- A service account, created at 1Password.com → Developer → Directory → Other → Create a Service Account. Choose its Environments at creation; access is read-only and cannot be changed afterwards. Use one service account per repo, scoped to the Environments listed in `OP_ENVIRONMENT_IDS`.
- Secret `OP_SERVICE_ACCOUNT_TOKEN`: the service account's token.
- Variable `OP_ENVIRONMENT_IDS`: every Environment the repo's workflows need, in precedence order, e.g. `b5zkkwxuutlttwbrv5xhgojye4 3i642eynjpsx2uctyqlexobgge <project-id>`. An iOS app needs Apple Development; a Homebrew formula needs Shared; a signed cask needs both.

Platform's own CI loads Shared only for its `grafana` job, which skips plan and apply until `OP_SERVICE_ACCOUNT_TOKEN` is set. `terraform-grafana.yml` loads it on pushes to `main` and on pull requests that change the Terraform ([Grafana Terraform](terraform.md)).

| Workflow | Variables |
| --- | --- |
| `ios-testflight.yml` | `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `DEVELOPMENT_TEAM` (Apple Development) |
| `release.yml` (cask signing, all optional) | `DEVELOPER_ID_P12`, `DEVELOPER_ID_P12_PASSWORD`, `NOTARY_KEY`, `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID` (Apple Development) |
| `homebrew.yml` | `TAP_DEPLOY_KEY` (Shared) |
| `terraform-grafana.yml` | `TF_TOKEN_app_terraform_io`, `GRAFANA_AUTH`, `GRAFANA_CLOUD_ACCESS_POLICY_TOKEN` (Shared; [Grafana Terraform](terraform.md)) |
| `scripts/generate-logo` (local) | `RECRAFT_API_KEY` (Shared) |

## Local development

Local secrets come from 1Password Environments mounted as `.env` files:

| Environment       | File                                 |
| ----------------- | ------------------------------------ |
| Shared            | `~/willsawyerrrr.dev/.env`           |
| Apple Development | `~/willsawyerrrr.dev/.env.apple`     |
| A project         | `~/willsawyerrrr.dev/<project>/.env` |

Run a command with `scripts/load-env`, listing the files it needs, shared first and the project last; the last wins on duplicate names:

```sh
scripts/load-env ~/willsawyerrrr.dev/.env ~/willsawyerrrr.dev/<project>/.env -- <command>
```

`load-env` reads each file with `cat`, so it works from `sh` (which `pnpm` runs scripts with) and accepts unquoted multi-line PEM values. Sourcing a mounted file with `.` loads nothing under `sh`, and runs the lines of a PEM value as commands under `bash` and `zsh`. To load into the current shell, run `eval "$(scripts/load-env --print <file>...)"`. Other projects call it by its path, `~/willsawyerrrr.dev/platform/main/scripts/load-env`.

`scripts/generate-logo` runs itself under `op run` with Shared (`3i642eynjpsx2uctyqlexobgge`) when `RECRAFT_API_KEY` is unset and the 1Password CLI is installed. Copy an Environment ID from the 1Password app → Developer → View Environments → Manage environment → Copy environment ID.
