# Queries and panels shared by `grafana-service` and `grafana-app`. Creates no resources.
locals {
  # App Observability span metrics label the service `service`; Loki labels it `service_name`.
  service_match = length(var.service_names) == 1 ? "=\"${var.service_names[0]}\"" : "=~\"${join("|", var.service_names)}\""
  span_kind     = var.kind == "server" ? "SPAN_KIND_SERVER" : "SPAN_KIND_CLIENT"
  spans         = "service_namespace=\"${var.service_namespace}\", service${local.service_match}, span_kind=\"${local.span_kind}\""
  logs          = "{service_namespace=\"${var.service_namespace}\", service_name${local.service_match}, deployment_environment=~\"$env\"}"
  requests      = "traces_spanmetrics_calls_total{${local.spans}, deployment_environment=~\"$env\"}"
  errors        = "traces_spanmetrics_calls_total{${local.spans}, deployment_environment=~\"$env\", status_code=\"STATUS_CODE_ERROR\"}"
  latency       = "traces_spanmetrics_latency{${local.spans}, deployment_environment=~\"$env\"}"
  # Log records `templates/swift` writes for MetricKit diagnostics (`app.crash`, `app.hang`, ...).
  diagnostics = "${local.logs} | event_name=~\"app[.].+\""
  noun        = var.kind == "server" ? "Requests" : "Outbound requests"

  request_rate = "sum(rate(${local.requests}[$__rate_interval]))"
  error_ratio  = "sum(rate(${local.errors}[$__rate_interval])) / sum(rate(${local.requests}[$__rate_interval]))"
  latency_quantiles = {
    for name, q in { p50 = 0.5, p95 = 0.95, p99 = 0.99 } :
    name => "histogram_quantile(${q}, sum(rate(${local.latency}[$__rate_interval])))"
  }

  prometheus = { type = "prometheus", uid = var.prometheus_datasource_uid }
  loki       = { type = "loki", uid = var.loki_datasource_uid }

  rate_panel = {
    type        = "timeseries"
    title       = "${local.noun} per second"
    datasource  = local.prometheus
    gridPos     = { x = 0, y = 0, w = 8, h = 8 }
    fieldConfig = { defaults = { unit = "reqps" }, overrides = [] }
    targets     = [{ refId = "A", datasource = local.prometheus, expr = local.request_rate, legendFormat = "requests" }]
  }
  error_panel = {
    type        = "timeseries"
    title       = "Error ratio"
    datasource  = local.prometheus
    gridPos     = { x = 8, y = 0, w = 8, h = 8 }
    fieldConfig = { defaults = { unit = "percentunit", min = 0 }, overrides = [] }
    targets     = [{ refId = "A", datasource = local.prometheus, expr = local.error_ratio, legendFormat = "errors" }]
  }
  latency_panel = {
    type        = "timeseries"
    title       = "Latency"
    datasource  = local.prometheus
    gridPos     = { x = 16, y = 0, w = 8, h = 8 }
    fieldConfig = { defaults = { unit = "s" }, overrides = [] }
    targets = [for name, expr in local.latency_quantiles : {
      refId        = name
      datasource   = local.prometheus
      expr         = expr
      legendFormat = name
    }]
  }
  operation_latency_panel = {
    type        = "timeseries"
    title       = "p95 latency by operation"
    datasource  = local.prometheus
    gridPos     = { x = 0, y = 20, w = 24, h = 8 }
    fieldConfig = { defaults = { unit = "s" }, overrides = [] }
    targets = [{
      refId        = "A"
      datasource   = local.prometheus
      expr         = "histogram_quantile(0.95, sum by (span_name) (rate(${local.latency}[$__rate_interval])))"
      legendFormat = "{{span_name}}"
    }]
  }
  logs_panel = {
    type       = "logs"
    title      = "Logs"
    datasource = local.loki
    gridPos    = { x = 0, y = 8, w = 24, h = 12 }
    options    = { showTime = true, sortOrder = "Descending", enableLogDetails = true }
    targets    = [{ refId = "A", datasource = local.loki, expr = local.logs }]
  }
  diagnostics_panel = {
    type        = "timeseries"
    title       = "MetricKit diagnostics"
    datasource  = local.loki
    gridPos     = { x = 0, y = 20, w = 24, h = 8 }
    fieldConfig = { defaults = { custom = { drawStyle = "bars" } }, overrides = [] }
    targets = [{
      refId        = "A"
      datasource   = local.loki
      expr         = "sum by (event_name) (count_over_time(${local.diagnostics} [$__auto]))"
      legendFormat = "{{event_name}}"
    }]
  }
  diagnostics_logs_panel = {
    type       = "logs"
    title      = "Crashes, hangs and exceptions"
    datasource = local.loki
    gridPos    = { x = 0, y = 28, w = 24, h = 12 }
    options    = { showTime = true, sortOrder = "Descending", enableLogDetails = true }
    targets    = [{ refId = "A", datasource = local.loki, expr = local.diagnostics }]
  }

  native = var.kind == "native"
}
