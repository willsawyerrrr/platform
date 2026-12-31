output "spans" {
  description = "Span metric label matchers for the services, without an environment."
  value       = local.spans
}

output "logs" {
  description = "Loki stream selector for the services' logs in `$env`."
  value       = local.logs
}

output "diagnostics" {
  description = "LogQL selecting the services' MetricKit diagnostics in `$env`."
  value       = local.diagnostics
}

output "request_rate" {
  description = "PromQL for requests per second in `$env`."
  value       = local.request_rate
}

output "error_ratio" {
  description = "PromQL for the fraction of spans with status `ERROR` in `$env`."
  value       = local.error_ratio
}

output "latency_quantiles" {
  description = "PromQL for p50, p95 and p99 span latency in `$env`, keyed `p50`, `p95`, `p99`."
  value       = local.latency_quantiles
}

output "dashboard_panels" {
  description = "Panels of a service dashboard, without IDs: RED and logs, plus p95 latency by operation for `server` or diagnostics for `native`."
  value = concat(
    [local.rate_panel, local.error_panel, local.latency_panel, local.logs_panel],
    [for p in [local.operation_latency_panel] : p if !local.native],
    [for p in [local.diagnostics_panel, local.diagnostics_logs_panel] : p if local.native],
  )
}

output "key_panels" {
  description = "Summary panels of the services, without IDs, laid out from `y = 0`: RED, plus diagnostics for `native`."
  value = concat(
    [local.rate_panel, local.error_panel, local.latency_panel],
    [for p in [merge(local.diagnostics_panel, { gridPos = merge(local.diagnostics_panel.gridPos, { y = 8 }) })] : p if local.native],
  )
}

output "env_variable" {
  description = "Dashboard template variable `env`, defaulting to `production`."
  value = {
    name    = "env"
    label   = "Environment"
    type    = "custom"
    query   = "production,preview,development"
    current = { text = "production", value = "production" }
    options = [for e in ["production", "preview", "development"] : { text = e, value = e, selected = e == "production" }]
  }
}

output "dashboard_uid" {
  description = "UID of the service dashboard `grafana-service` creates for the first service."
  value       = substr(replace("${var.service_namespace}-${var.service_names[0]}", "/[^A-Za-z0-9_-]/", "-"), 0, 40)
}
