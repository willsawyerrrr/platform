locals {
  # App Observability span metrics label the service `service`; Loki labels it `service_name`.
  span_kind = var.kind == "server" ? "SPAN_KIND_SERVER" : "SPAN_KIND_CLIENT"
  spans     = "service_namespace=\"${var.service_namespace}\", service=\"${var.service_name}\", span_kind=\"${local.span_kind}\""
  logs      = "{service_namespace=\"${var.service_namespace}\", service_name=\"${var.service_name}\", deployment_environment=~\"$env\"}"
  requests  = "traces_spanmetrics_calls_total{${local.spans}, deployment_environment=~\"$env\"}"
  errors    = "traces_spanmetrics_calls_total{${local.spans}, deployment_environment=~\"$env\", status_code=\"STATUS_CODE_ERROR\"}"
  latency   = "traces_spanmetrics_latency{${local.spans}, deployment_environment=~\"$env\"}"
  # Log records `templates/swift` writes for MetricKit diagnostics (`app.crash`, `app.hang`, ...).
  diagnostics = "${local.logs} | event_name=~\"app[.].+\""
  noun        = var.kind == "server" ? "Requests" : "Outbound requests"

  prometheus = { type = "prometheus", uid = var.prometheus_datasource_uid }
  loki       = { type = "loki", uid = var.loki_datasource_uid }

  red_panels = [
    {
      type        = "timeseries"
      title       = "${local.noun} per second"
      datasource  = local.prometheus
      gridPos     = { x = 0, y = 0, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "reqps" }, overrides = [] }
      targets = [{
        refId        = "A"
        datasource   = local.prometheus
        expr         = "sum(rate(${local.requests}[$__rate_interval]))"
        legendFormat = "requests"
      }]
    },
    {
      type        = "timeseries"
      title       = "Error ratio"
      datasource  = local.prometheus
      gridPos     = { x = 8, y = 0, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "percentunit", min = 0 }, overrides = [] }
      targets = [{
        refId        = "A"
        datasource   = local.prometheus
        expr         = "sum(rate(${local.errors}[$__rate_interval])) / sum(rate(${local.requests}[$__rate_interval]))"
        legendFormat = "errors"
      }]
    },
    {
      type        = "timeseries"
      title       = "Latency"
      datasource  = local.prometheus
      gridPos     = { x = 16, y = 0, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "s" }, overrides = [] }
      targets = [for name, q in { p50 = 0.5, p95 = 0.95, p99 = 0.99 } : {
        refId        = name
        datasource   = local.prometheus
        expr         = "histogram_quantile(${q}, sum(rate(${local.latency}[$__rate_interval])))"
        legendFormat = name
      }]
    },
    {
      type       = "logs"
      title      = "Logs"
      datasource = local.loki
      gridPos    = { x = 0, y = 8, w = 24, h = 12 }
      options    = { showTime = true, sortOrder = "Descending", enableLogDetails = true }
      targets    = [{ refId = "A", datasource = local.loki, expr = local.logs }]
    },
  ]

  native_panels = [
    {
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
    },
    {
      type       = "logs"
      title      = "Crashes, hangs and exceptions"
      datasource = local.loki
      gridPos    = { x = 0, y = 28, w = 24, h = 12 }
      options    = { showTime = true, sortOrder = "Descending", enableLogDetails = true }
      targets    = [{ refId = "A", datasource = local.loki, expr = local.diagnostics }]
    },
  ]
}

resource "grafana_dashboard" "this" {
  folder = var.folder_uid
  config_json = jsonencode({
    uid           = substr(replace("${var.service_namespace}-${var.service_name}", "/[^A-Za-z0-9_-]/", "-"), 0, 40)
    title         = "${var.service_namespace} / ${var.service_name}"
    tags          = [var.service_namespace, var.kind]
    timezone      = "browser"
    schemaVersion = 41
    time          = { from = "now-24h", to = "now" }
    templating = {
      list = [{
        name    = "env"
        label   = "Environment"
        type    = "custom"
        query   = "production,preview,development"
        current = { text = "production", value = "production" }
        options = [for e in ["production", "preview", "development"] : { text = e, value = e, selected = e == "production" }]
      }]
    }
    panels = [for i, p in concat(local.red_panels, [for p in local.native_panels : p if var.kind == "native"]) : merge(p, { id = i + 1 })]
  })
}
