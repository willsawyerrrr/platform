variable "service_namespace" {
  description = "The services' `service.namespace`: their repo name."
  type        = string
}

variable "service_names" {
  description = "The `service.name`s the queries cover; more than one sums across them."
  type        = list(string)

  validation {
    condition     = length(var.service_names) > 0
    error_message = "service_names must not be empty."
  }
}

variable "kind" {
  description = "`server` (server spans) or `native` (outbound client spans, plus MetricKit diagnostics)."
  type        = string

  validation {
    condition     = contains(["server", "native"], var.kind)
    error_message = "kind must be \"server\" or \"native\"."
  }
}

variable "prometheus_datasource_uid" {
  description = "UID of the Prometheus data source holding the App Observability span metrics."
  type        = string
  default     = "grafanacloud-prom"
}

variable "loki_datasource_uid" {
  description = "UID of the Loki data source holding the services' logs."
  type        = string
  default     = "grafanacloud-logs"
}
