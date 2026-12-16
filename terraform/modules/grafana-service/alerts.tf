locals {
  alert_requests = "sum(increase(traces_spanmetrics_calls_total{${module.panels.spans}, deployment_environment=\"production\"}[${var.alert_window}]))"
  alert_errors   = "sum(increase(traces_spanmetrics_calls_total{${module.panels.spans}, deployment_environment=\"production\", status_code=\"STATUS_CODE_ERROR\"}[${var.alert_window}]))"
  alert_p95      = "histogram_quantile(0.95, sum(rate(traces_spanmetrics_latency{${module.panels.spans}, deployment_environment=\"production\"}[${var.alert_window}])))"
  # Drops the result while traffic is below `alert_min_requests`, so the rule reads as no data.
  enough_traffic = "and on() (${local.alert_requests} >= ${var.alert_min_requests})"

  alerts = {
    "High error ratio" = {
      expr      = "${local.alert_errors} / ${local.alert_requests} ${local.enough_traffic}"
      threshold = var.error_ratio_threshold
      summary   = "${var.service_namespace}/${var.service_name}: {{ humanizePercentage $values.A.Value }} of production requests failed over the last ${var.alert_window}."
    }
    "High p95 latency" = {
      expr      = "${local.alert_p95} ${local.enough_traffic}"
      threshold = var.latency_p95_threshold_seconds
      summary   = "${var.service_namespace}/${var.service_name}: production p95 latency is {{ humanizeDuration $values.A.Value }} over the last ${var.alert_window}."
    }
  }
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
