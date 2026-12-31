mock_provider "grafana" {}

variables {
  service_namespace = "nest"
  service_name      = "edge-functions"
  kind              = "server"
  folder_uid        = "services"
}

run "defaults" {
  command = plan

  assert {
    condition     = [for r in grafana_rule_group.this[0].rule : r.name] == ["High error ratio", "High p95 latency"]
    error_message = "Unexpected rules."
  }

  assert {
    condition     = strcontains(local.alerts["High p95 latency"].expr, "sum by (span_name)")
    error_message = "Latency is not evaluated per operation."
  }

  assert {
    condition     = !strcontains(local.alerts["High p95 latency"].expr, "span_name!=")
    error_message = "The default latency rule excludes operations."
  }
}

run "latency_operations" {
  command = plan

  variables {
    latency_operations = {
      "budget-line" = { p95_threshold_seconds = 2 }
      "up-sync"     = { p95_threshold_seconds = 30, window = "24h", min_requests = 10 }
    }
  }

  assert {
    condition = [for r in grafana_rule_group.this[0].rule : r.name] == [
      "High error ratio", "High p95 latency", "High p95 latency: budget-line", "High p95 latency: up-sync",
    ]
    error_message = "Unexpected rules."
  }

  assert {
    condition     = strcontains(local.alerts["High p95 latency"].expr, "span_name!=\"budget-line\", span_name!=\"up-sync\"")
    error_message = "The default latency rule covers operations with their own rule."
  }

  assert {
    condition = alltrue([
      local.alerts["High p95 latency: budget-line"].threshold == 2,
      strcontains(local.alerts["High p95 latency: budget-line"].expr, "[10m])) >= 20"),
      local.alerts["High p95 latency: up-sync"].threshold == 30,
      strcontains(local.alerts["High p95 latency: up-sync"].expr, "span_name=\"up-sync\"}[24h])) >= 10"),
    ])
    error_message = "Operation settings are not applied over the defaults."
  }
}

run "native" {
  command = plan

  variables {
    kind = "native"
  }

  assert {
    condition     = length(grafana_rule_group.this) == 0
    error_message = "A native service has alerts."
  }
}
