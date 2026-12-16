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

resource "grafana_frontend_o11y_app" "nest_pwa" {
  stack_id             = local.stack_id
  name                 = "nest-pwa"
  allowed_origins      = ["https://nest.willsawyerrrr.dev"]
  extra_log_attributes = {}
  settings             = {}
}
