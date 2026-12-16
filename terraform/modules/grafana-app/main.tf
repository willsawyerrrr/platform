locals {
  kinds = { for kind in ["server", "native"] : kind => sort([for name, k in var.services : name if k == kind]) }
}

module "service" {
  source   = "../grafana-panels"
  for_each = var.services

  service_namespace         = var.service_namespace
  service_names             = [each.key]
  kind                      = each.value
  prometheus_datasource_uid = var.prometheus_datasource_uid
  loki_datasource_uid       = var.loki_datasource_uid
}

# Each kind's services together, for the summary.
module "kind" {
  source   = "../grafana-panels"
  for_each = { for kind, names in local.kinds : kind => names if length(names) > 0 }

  service_namespace         = var.service_namespace
  service_names             = each.value
  kind                      = each.key
  prometheus_datasource_uid = var.prometheus_datasource_uid
  loki_datasource_uid       = var.loki_datasource_uid
}

locals {
  prometheus = { type = "prometheus", uid = var.prometheus_datasource_uid }
  loki       = { type = "loki", uid = var.loki_datasource_uid }
  servers    = contains(keys(module.kind), "server")
  natives    = contains(keys(module.kind), "native")

  # Faro writes logfmt lines to Loki, labelled `app_id`, `kind` (`event`, `measurement`, `exception`, `log`) and `deployment_environment`.
  faro            = var.faro_app == null ? null : "app_id=\"${var.faro_app.id}\", deployment_environment=~\"$env\""
  faro_exceptions = local.faro == null ? null : "{${local.faro}, kind=\"exception\"}"
  faro_page_loads = local.faro == null ? null : "{${local.faro}, kind=\"event\"} | logfmt | event_name=\"faro.performance.navigation\""
  faro_url        = var.faro_app == null ? null : "/a/grafana-kowalski-app/apps/${var.faro_app.id}"

  server_panels = [for p in [
    {
      type        = "timeseries"
      title       = "Requests per second"
      description = "Across server services."
      datasource  = local.prometheus
      gridPos     = { x = 0, y = 1, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "reqps" }, overrides = [] }
      targets     = [{ refId = "A", datasource = local.prometheus, expr = try(module.kind["server"].request_rate, null), legendFormat = "requests" }]
    },
    {
      type        = "timeseries"
      title       = "Error ratio"
      description = "Across server services."
      datasource  = local.prometheus
      gridPos     = { x = 8, y = 1, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "percentunit", min = 0 }, overrides = [] }
      targets     = [{ refId = "A", datasource = local.prometheus, expr = try(module.kind["server"].error_ratio, null), legendFormat = "errors" }]
    },
    {
      type        = "timeseries"
      title       = "p95 latency"
      description = "Across server services."
      datasource  = local.prometheus
      gridPos     = { x = 16, y = 1, w = 8, h = 8 }
      fieldConfig = { defaults = { unit = "s" }, overrides = [] }
      targets     = [{ refId = "A", datasource = local.prometheus, expr = try(module.kind["server"].latency_quantiles.p95, null), legendFormat = "p95" }]
    },
  ] : p if local.servers]

  # Counts over the dashboard's time range.
  stats = concat(
    [for title, event in { Crashes = "app.crash", Hangs = "app.hang" } : {
      title                        = title
      expr                         = "sum(count_over_time(${module.kind["native"].diagnostics} | event_name=\"${event}\" [$__range]))"
    } if local.natives],
    [for title, expr in { "Frontend errors" = local.faro_exceptions, "Page loads" = local.faro_page_loads } : {
      title                                 = title
      expr                                  = "sum(count_over_time(${expr} [$__range]))"
    } if local.faro != null],
  )
  stats_y = local.servers ? 9 : 1
  stat_panels = [for i, s in local.stats : {
    type        = "stat"
    title       = s.title
    datasource  = local.loki
    gridPos     = { x = i * floor(24 / length(local.stats)), y = local.stats_y, w = floor(24 / length(local.stats)), h = 5 }
    fieldConfig = { defaults = { noValue = "0" }, overrides = [] }
    options     = { reduceOptions = { calcs = ["lastNotNull"] } }
    targets     = [{ refId = "A", datasource = local.loki, expr = s.expr, queryType = "instant" }]
  }]

  logs_y = local.stats_y + (length(local.stats) > 0 ? 5 : 0)
  error_logs_panel = {
    type       = "logs"
    title      = "Errors"
    datasource = local.loki
    gridPos    = { x = 0, y = local.logs_y, w = 24, h = 10 }
    options    = { showTime = true, sortOrder = "Descending", enableLogDetails = true }
    targets = concat(
      [{ refId = "A", datasource = local.loki, expr = "{service_namespace=\"${var.service_namespace}\", deployment_environment=~\"$env\"} | detected_level=\"error\"" }],
      [for e in [local.faro_exceptions] : { refId = "B", datasource = local.loki, expr = e } if e != null],
    )
  }

  summary = concat(
    [{ type = "row", title = "Overview", collapsed = false, gridPos = { x = 0, y = 0, w = 24, h = 1 }, panels = [] }],
    local.server_panels,
    local.stat_panels,
    [local.error_logs_panel],
  )
  rows_y = local.logs_y + 10

  service_rows = [for name in concat(local.kinds.server, local.kinds.native) : {
    title  = name
    link   = { title = "${var.service_namespace} / ${name}", url = "/d/${module.service[name].dashboard_uid}" }
    panels = module.service[name].key_panels
  }]
  faro_rows = [for app in [var.faro_app] : {
    title = app.name
    link  = { title = "Frontend Observability: ${app.name}", url = local.faro_url }
    panels = [
      for i, p in { "Page loads" = local.faro_page_loads, "Frontend errors" = local.faro_exceptions } : {
        type                     = "timeseries"
        title                    = i
        datasource               = local.loki
        gridPos                  = { x = i == "Page loads" ? 0 : 12, y = 0, w = 12, h = 8 }
        fieldConfig              = { defaults = { custom = { drawStyle = "bars" } }, overrides = [] }
        targets                  = [{ refId = "A", datasource = local.loki, expr = "sum(count_over_time(${p} [$__auto]))", legendFormat = i }]
      }
    ]
  } if app != null]

  # Collapsed rows nest their panels; IDs are 100 × (row + 1) plus the panel's index.
  rows = [for r, row in concat(local.service_rows, local.faro_rows) : {
    id        = 100 * (r + 1)
    type      = "row"
    title     = row.title
    collapsed = true
    gridPos   = { x = 0, y = local.rows_y + r, w = 24, h = 1 }
    panels = [for i, p in row.panels : merge(p, {
      id      = 100 * (r + 1) + i + 1
      gridPos = merge(p.gridPos, { y = local.rows_y + r + 1 + p.gridPos.y })
      links   = [row.link]
    })]
  }]
}

resource "grafana_dashboard" "this" {
  folder = var.folder_uid
  config_json = jsonencode({
    uid           = var.service_namespace
    title         = var.title
    tags          = [var.service_namespace, "app-overview"]
    timezone      = "browser"
    schemaVersion = 41
    time          = { from = "now-24h", to = "now" }
    templating    = { list = [values(module.service)[0].env_variable] }
    links = [for row in concat(local.service_rows, local.faro_rows) : merge(row.link, {
      type        = "link"
      icon        = "dashboard"
      targetBlank = false
    })]
    panels = concat([for i, p in local.summary : merge(p, { id = i + 1 })], local.rows)
  })
}
