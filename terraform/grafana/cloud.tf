# Cloud resources created before this configuration, adopted with `import` blocks.

data "grafana_cloud_access_policies" "existing" {
  for_each      = toset(["otlp-write"])
  name_filter   = each.key
  region_filter = local.region
}

import {
  to = grafana_cloud_access_policy.otlp_write
  id = "${local.region}:${one(data.grafana_cloud_access_policies.existing["otlp-write"].access_policies).id}"
}

# Servers' and the telemetry relay's OTLP gateway credentials.
resource "grafana_cloud_access_policy" "otlp_write" {
  region       = local.region
  name         = "otlp-write"
  display_name = "OTLP Write"
  scopes       = ["logs:write", "traces:write", "metrics:write"]

  realm {
    type       = "stack"
    identifier = local.stack_id
  }
}

import {
  to = grafana_frontend_o11y_app.nest_pwa
  id = "${local.stack_id}:741"
}

resource "grafana_frontend_o11y_app" "nest_pwa" {
  stack_id             = local.stack_id
  name                 = "nest-pwa"
  allowed_origins      = ["https://nest.willsawyerrrr.dev"]
  extra_log_attributes = {}
  settings             = {}
}
