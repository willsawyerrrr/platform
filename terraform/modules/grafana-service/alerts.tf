locals {
  alert_spans    = "${module.panels.spans}, deployment_environment=\"production\""
  alert_requests = "sum(increase(traces_spanmetrics_calls_total{${local.alert_spans}}[${var.alert_window}]))"
  alert_errors   = "sum(increase(traces_spanmetrics_calls_total{${local.alert_spans}, status_code=\"STATUS_CODE_ERROR\"}[${var.alert_window}]))"

  error_alert = {
    "High error ratio" = {
      # Drops the result while traffic is below `alert_min_requests`, so the rule reads as no data.
      expr      = "${local.alert_errors} / ${local.alert_requests} and on() (${local.alert_requests} >= ${var.alert_min_requests})"
      threshold = var.error_ratio_threshold
      summary   = "${var.service_namespace}/${var.service_name}: {{ humanizePercentage $values.A.Value }} of production requests failed over the last ${var.alert_window}."
    }
  }

  # One rule for every operation without its own entry in `latency_operations`, and one per entry.
  latency_rules = merge(
    {
      "High p95 latency" = {
        spans        = join(", ", concat([local.alert_spans], [for o in keys(var.latency_operations) : "span_name!=${jsonencode(o)}"]))
        threshold    = var.latency_p95_threshold_seconds
        window       = var.alert_window
        min_requests = var.alert_min_requests
      }
    },
    {
      for o, c in var.latency_operations : "High p95 latency: ${o}" => {
        spans        = "${local.alert_spans}, span_name=${jsonencode(o)}"
        threshold    = c.p95_threshold_seconds
        window       = coalesce(c.window, var.alert_window)
        min_requests = coalesce(c.min_requests, var.alert_min_requests)
      }
    },
  )

  latency_alerts = {
    for name, r in local.latency_rules : name => {
      expr = join(" ", [
        "histogram_quantile(0.95, sum by (span_name) (rate(traces_spanmetrics_latency{${r.spans}}[${r.window}])))",
        "and on (span_name) (sum by (span_name) (increase(traces_spanmetrics_calls_total{${r.spans}}[${r.window}])) >= ${r.min_requests})",
      ])
      threshold = r.threshold
      summary   = "${var.service_namespace}/${var.service_name}: production p95 latency of {{ $labels.span_name }} is {{ humanizeDuration $values.A.Value }} over the last ${r.window}."
    }
  }

  alerts = merge(local.error_alert, local.latency_alerts)
}

resource "grafana_rule_group" "this" {
  count            = var.kind == "server" ? 1 : 0
  name             = "${var.service_namespace}/${var.service_name}"
  folder_uid       = var.folder_uid
  interval_seconds = 60

  dynamic "rule" {
    for_each = local.alerts
    content {
      name           = rule.key
      condition      = "B"
      for            = var.alert_for
      no_data_state  = "OK"
      exec_err_state = "Error"
      labels = {
        service_namespace = var.service_namespace
        service_name      = var.service_name
      }
      annotations = {
        summary       = rule.value.summary
        dashboard_url = grafana_dashboard.this.url
      }

      data {
        ref_id         = "A"
        datasource_uid = var.prometheus_datasource_uid
        relative_time_range {
          from = 600
          to   = 0
        }
        model = jsonencode({ refId = "A", expr = rule.value.expr, instant = true })
      }

      data {
        ref_id         = "B"
        datasource_uid = "__expr__"
        relative_time_range {
          from = 0
          to   = 0
        }
        model = jsonencode({
          refId      = "B"
          type       = "threshold"
          expression = "A"
          conditions = [{ evaluator = { type = "gt", params = [rule.value.threshold] } }]
        })
      }

      dynamic "notification_settings" {
        for_each = var.contact_point == null ? [] : [var.contact_point]
        content {
          contact_point = notification_settings.value
        }
      }
    }
  }
}
