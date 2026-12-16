mock_provider "grafana" {}

variables {
  service_namespace = "nest"
  title             = "Nest"
  folder_uid        = "services"
  services = {
    "mcp-server" = "server"
    "ios"        = "native"
  }
  faro_app = { name = "nest-pwa", id = "741" }
}

run "full" {
  command = plan

  assert {
    condition     = jsondecode(grafana_dashboard.this.config_json).uid == "nest"
    error_message = "UID is not the namespace."
  }

  assert {
    condition     = contains(jsondecode(grafana_dashboard.this.config_json).tags, "app-overview")
    error_message = "Not tagged app-overview."
  }

  assert {
    condition = [for l in jsondecode(grafana_dashboard.this.config_json).links : l.url] == [
      "/d/nest-mcp-server", "/d/nest-ios", "/a/grafana-kowalski-app/apps/741",
    ]
    error_message = "Links don't cover every service dashboard and the Faro app."
  }

  assert {
    condition = [for p in jsondecode(grafana_dashboard.this.config_json).panels : p.title if p.type == "row"] == [
      "Overview", "mcp-server", "ios", "nest-pwa",
    ]
    error_message = "Rows don't cover every service."
  }

  assert {
    condition = length(distinct(flatten([
      for p in jsondecode(grafana_dashboard.this.config_json).panels : concat([p.id], [for n in try(p.panels, []) : n.id])
      ]))) == length(flatten([
      for p in jsondecode(grafana_dashboard.this.config_json).panels : concat([p.id], [for n in try(p.panels, []) : n.id])
    ]))
    error_message = "Panel IDs are not unique."
  }
}

run "native_only" {
  command = plan

  variables {
    services = { "ios" = "native" }
    faro_app = null
  }

  assert {
    condition = [for p in jsondecode(grafana_dashboard.this.config_json).panels : p.title if p.type != "row"] == [
      "Crashes", "Hangs", "Errors",
    ]
    error_message = "Summary should hold only native stats and errors."
  }
}

run "server_only" {
  command = plan

  variables {
    services = { "web" = "server" }
    faro_app = null
  }

  assert {
    condition = [for p in jsondecode(grafana_dashboard.this.config_json).panels : p.title if p.type != "row"] == [
      "Requests per second", "Error ratio", "p95 latency", "Errors",
    ]
    error_message = "Summary should hold only server RED and errors."
  }
}
