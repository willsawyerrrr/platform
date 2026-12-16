variable "service_namespace" {
  description = "The app's `service.namespace`: its repo name. Also the dashboard's UID."
  type        = string
}

variable "title" {
  description = "Dashboard title: the app's display name in title case, e.g. `Nest`."
  type        = string
}

variable "services" {
  description = "Every `service.name` in the namespace with a `grafana-service` dashboard, mapped to its `kind` (`server` or `native`)."
  type        = map(string)

  validation {
    condition     = alltrue([for k in values(var.services) : contains(["server", "native"], k)])
    error_message = "Each service's kind must be \"server\" or \"native\"."
  }
}

variable "faro_app" {
  description = "The app's Frontend Observability (Faro) app, for a web frontend; `null` if it has none."
  type = object({
    name = string
    id   = string
  })
  default = null
}

variable "folder_uid" {
  description = "UID of the folder holding the dashboard."
  type        = string
}

variable "prometheus_datasource_uid" {
  description = "UID of the Prometheus data source holding the App Observability span metrics."
  type        = string
  default     = "grafanacloud-prom"
}

variable "loki_datasource_uid" {
  description = "UID of the Loki data source holding the app's logs and Faro telemetry."
  type        = string
  default     = "grafanacloud-logs"
}
