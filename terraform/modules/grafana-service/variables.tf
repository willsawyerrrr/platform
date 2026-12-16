variable "service_namespace" {
  description = "The service's `service.namespace`: its repo name."
  type        = string
}

variable "service_name" {
  description = "The service's `service.name`, e.g. `web`, `server`, `ios`."
  type        = string
}

variable "kind" {
  description = "`server` (RED from server spans, with alerts) or `native` (RED from client spans, plus MetricKit diagnostics; no alerts)."
  type        = string

  validation {
    condition     = contains(["server", "native"], var.kind)
    error_message = "kind must be \"server\" or \"native\"."
  }
}

variable "folder_uid" {
  description = "UID of the folder holding the dashboard and alert rules."
  type        = string
}

variable "prometheus_datasource_uid" {
  description = "UID of the Prometheus data source holding the App Observability span metrics."
  type        = string
  default     = "grafanacloud-prom"
}

variable "loki_datasource_uid" {
  description = "UID of the Loki data source holding the service's logs."
  type        = string
  default     = "grafanacloud-logs"
}

variable "contact_point" {
  description = "Contact point the alerts notify directly; `null` routes them through the notification policy."
  type        = string
  default     = null
}

variable "error_ratio_threshold" {
  description = "Fraction of failed server spans (5xx responses and thrown errors) that fires the error alert."
  type        = number
  default     = 0.05
}

variable "latency_p95_threshold_seconds" {
  description = "p95 server span duration, in seconds, that fires the latency alert."
  type        = number
  default     = 1
}

variable "alert_min_requests" {
  description = "Requests in the alert window below which neither alert evaluates, so a handful of slow or failed requests on an idle service stays quiet."
  type        = number
  default     = 20
}

variable "alert_window" {
  description = "PromQL range the alert queries cover."
  type        = string
  default     = "10m"
}

variable "alert_for" {
  description = "How long a condition must hold before its alert fires."
  type        = string
  default     = "5m"
}
