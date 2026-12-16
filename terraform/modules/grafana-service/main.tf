module "panels" {
  source = "../grafana-panels"

  service_namespace         = var.service_namespace
  service_names             = [var.service_name]
  kind                      = var.kind
  prometheus_datasource_uid = var.prometheus_datasource_uid
  loki_datasource_uid       = var.loki_datasource_uid
}

resource "grafana_dashboard" "this" {
  folder = var.folder_uid
  config_json = jsonencode({
    uid           = module.panels.dashboard_uid
    title         = "${var.service_namespace} / ${var.service_name}"
    tags          = [var.service_namespace, var.kind]
    timezone      = "browser"
    schemaVersion = 41
    time          = { from = "now-24h", to = "now" }
    templating    = { list = [module.panels.env_variable] }
    panels        = [for i, p in module.panels.dashboard_panels : merge(p, { id = i + 1 })]
  })
}
