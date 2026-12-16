locals {
  stack_id = 1964423
  region   = "prod-au-southeast-1"
}

resource "grafana_folder" "services" {
  uid   = "services"
  title = "Services"
}

resource "grafana_folder" "platform" {
  uid   = "platform"
  title = "Platform"
}

resource "grafana_apps_notifications_receiver_v1beta1" "email" {
  metadata {
    uid = "email"
  }

  spec {
    title = "Email"

    email_v1 {
      uid          = "email"
      addresses    = [var.alert_email]
      single_email = true
    }
  }
}

# The stack's default routing tree always exists, so it is adopted rather than created.
import {
  to = grafana_apps_notifications_routingtree_v1beta1.default
  id = "user-defined"
}

resource "grafana_apps_notifications_routingtree_v1beta1" "default" {
  metadata {
    uid = "user-defined"
  }

  spec {
    defaults {
      receiver        = grafana_apps_notifications_receiver_v1beta1.email.spec.title
      group_by        = ["grafana_folder", "alertname", "service_namespace", "service_name"]
      group_wait      = "30s"
      group_interval  = "5m"
      repeat_interval = "4h"
    }
  }
}
