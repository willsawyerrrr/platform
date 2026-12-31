# Grafana Terraform

Grafana Cloud configuration lives in code, applied with the [`grafana/grafana`](https://registry.terraform.io/providers/grafana/grafana/latest/docs) provider. State lives in HCP Terraform (organization `willsawyerrrr-dev`), one workspace per root, in local execution mode: GitHub Actions runs the plans and applies.

## Layout

| Path | Holds |
| --- | --- |
| `terraform/grafana` | Stack-wide configuration, workspace `platform-grafana`: the `Services` and `Platform` folders, the org home dashboard, the `Email` contact point (`will@willsawyerrrr.dev`, the `alert_email` variable), the default notification policy, the Cloud access policy `otlp-write`, and the `nest-pwa` Faro app (ID 741) |
| `terraform/modules/grafana-service` | One service's dashboard and alert rules |
| `terraform/modules/grafana-app` | One app's overview dashboard, covering all its services |
| `terraform/modules/grafana-panels` | The queries and panels both share, so the two dashboards can't drift; creates no resources |
| `.github/workflows/terraform-grafana.yml` | Reusable workflow: `fmt` and `validate` always, `plan` on pull requests that change the Terraform, `apply` on pushes to `main` |

To adopt a resource that already exists, add an `import` block, apply it, then delete the block.

## `grafana-service`

From [Telemetry](telemetry.md)'s App Observability span metrics (`traces_spanmetrics_calls_total`, `traces_spanmetrics_latency`, labelled `service_namespace` and `service`) and Loki logs:

- A dashboard `<namespace> / <name>` with an environment selector: request rate, error ratio, p50/p95/p99 latency and logs. `kind = "server"` reads server spans and adds p95 latency by operation (span name); `kind = "native"` reads the app's outbound client spans and adds the MetricKit diagnostics `templates/swift` logs (`event_name` `app.crash`, `app.hang`, …).
- For `kind = "server"`, production alert rules on the error ratio and on p95 latency, each over `alert_window` (10m) and held for `alert_for` (5m). Alerts route through the notification policy unless `contact_point` is set.
  - **Error ratio**, across the service: above `error_ratio_threshold` (default 5%), evaluated from `alert_min_requests` (20) requests in the window. Span metrics carry no HTTP status, so it counts server spans with status `ERROR`: 5xx responses and thrown errors, not 4xx.
  - **p95 latency**, per operation: above `latency_p95_threshold_seconds` (default 1 s), evaluated for each span name with at least `alert_min_requests` requests in the window. The alert names the operation. An operation that is normally slower, or called too rarely to reach the minimum, gets its own rule through `latency_operations`:

    ```hcl
    latency_operations = {
      "nightly-sync" = { p95_threshold_seconds = 30, window = "24h", min_requests = 10 }
    }
    ```

## `grafana-app`

An overview dashboard titled after the app (`title`, e.g. `Nest`), UID `<namespace>`, tagged `<namespace>` and `app-overview`, with the same environment selector. `services` maps each service with a `grafana-service` dashboard to its `kind`; `faro_app` (`{ name, id }`) adds a web frontend's [Frontend Observability](https://grafana.com/docs/grafana-cloud/monitor-applications/frontend-observability/) app.

- **Overview** row: request rate, error ratio and p95 latency summed across `server` services; crash and hang counts (MetricKit `app.crash`, `app.hang`) across `native` services; Faro error and page-load counts; and error-level logs (`detected_level="error"`) across the namespace, plus Faro exceptions.
- One collapsed row per service with its RED panels (and MetricKit diagnostics for `native`), each linking to the service's dashboard, then one for the Faro app linking to Frontend Observability. The dashboard's links lead to the same places.

Faro sends to Loki as logfmt lines labelled `app_id`, `kind` (`event`, `measurement`, `exception`, `log`) and `deployment_environment`: exceptions are `{app_id="<id>", kind="exception"}` and page loads `{app_id="<id>", kind="event"} | logfmt | event_name="faro.performance.navigation"`.

## Home dashboard

`terraform/grafana` sets the org home dashboard (`grafana_organization_preferences`) to `Home` (UID `home`, `Platform` folder): a dashboard list of everything tagged `app-overview`, so each app's overview appears there once applied. It sets only the home dashboard; the org's theme, timezone and week start stay at their defaults.

## Adopting it in an app

Add `grafana/main.tf`:

```hcl
terraform {
  required_version = "~> 1.17"

  cloud {
    organization = "willsawyerrrr-dev"

    workspaces {
      name = "<repo>-grafana"
    }
  }

  required_providers {
    grafana = {
      source  = "grafana/grafana"
      version = "~> 5.3"
    }
  }
}

provider "grafana" {
  url = "https://willsawyerrrrdev.grafana.net"
}

locals {
  services = {
    "web" = "server"
  }
}

module "service" {
  source   = "git::https://github.com/willsawyerrrr/platform.git//terraform/modules/grafana-service?ref=main"
  for_each = local.services

  service_namespace = "<repo>"
  service_name      = each.key
  kind              = each.value
  folder_uid        = "services"
}

module "app" {
  source = "git::https://github.com/willsawyerrrr/platform.git//terraform/modules/grafana-app?ref=main"

  service_namespace = "<repo>"
  title             = "<App>"
  services          = local.services
  folder_uid        = "services"
}
```

Then `terraform -chdir=grafana init` under `scripts/load-env` (below), commit `.terraform.lock.hcl` after `terraform providers lock -platform=linux_amd64 -platform=darwin_arm64`, ignore `.terraform/`, and call the workflow from CI, adding the job to `CI Status`'s `needs:`:

```yaml
grafana:
  uses: willsawyerrrr/platform/.github/workflows/terraform-grafana.yml@main
  with:
    workspace: <repo>-grafana
  secrets:
    OP_SERVICE_ACCOUNT_TOKEN: ${{ secrets.OP_SERVICE_ACCOUNT_TOKEN }}
```

A pull request plans only when it changes the root (`working-directory`), a local module the root calls, or `.github/workflows/terraform-grafana.yml`; otherwise the job skips loading credentials and planning, leaves a notice, and stays green. Modules sourced from git (`ref=main`) can't change in the app's pull request: a platform pull request changing a shared module is checked by its `grafana-modules` job, and each app's next push to `main` applies it.

Grafana Cloud suspends an idle instance and answers `503` while a request wakes it, so the workflow waits up to ten minutes for the instance before running Terraform.

The repo's `OP_ENVIRONMENT_IDS` must include Shared. The workflow creates the workspace in local execution mode if it is missing (`terraform init` alone creates it in remote mode).

## Credentials

`TF_TOKEN_app_terraform_io` is a team token for the `owners` team (HCP Terraform → Organization settings → Teams → owners → Create a team token): organization tokens can't lock or write workspace state. The workflow loads `TF_TOKEN_app_terraform_io`, `GRAFANA_AUTH` and `GRAFANA_CLOUD_ACCESS_POLICY_TOKEN` from the Shared 1Password Environment ([1Password Environments](1password-environments.md)). Without `OP_SERVICE_ACCOUNT_TOKEN`, or with any of the three missing, plan and apply are skipped and the run stays green.

To create the Grafana credentials and add both to the Shared Environment:

1. `GRAFANA_AUTH`: in Grafana, Administration → Users and access → Service accounts → Add service account, display name `terraform`, role Admin. Add service account token, name `terraform`, no expiry; the token is the value.
2. `GRAFANA_CLOUD_ACCESS_POLICY_TOKEN`: in Grafana, Administration → Users and access → Cloud access policies (or grafana.com → Security → Access Policies) → Create access policy, name `terraform`, realm the `willsawyerrrr-dev` organization (all stacks), scopes `accesspolicies:read`, `accesspolicies:write`, `accesspolicies:delete`, `stacks:read`, `frontend-observability:read`, `frontend-observability:write`, `frontend-observability:delete`. Add token, name `terraform`, no expiry; the token is the value.

Store each in 1Password → Developer → Environments → Shared. Platform's own CI also needs the `OP_SERVICE_ACCOUNT_TOKEN` secret and `OP_ENVIRONMENT_IDS` variable (Shared) before its `grafana` job plans and applies.

Review a plan that imports resources in a pull request before merging: any difference between the code and the live resource shows there as an in-place update.

## Local runs

```sh
cd terraform/grafana
~/willsawyerrrr.dev/platform/main/scripts/load-env ~/willsawyerrrr.dev/.env -- terraform init
~/willsawyerrrr.dev/platform/main/scripts/load-env ~/willsawyerrrr.dev/.env -- terraform plan
```

Apply only through CI.
