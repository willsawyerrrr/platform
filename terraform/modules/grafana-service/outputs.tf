output "dashboard_url" {
  description = "URL of the service's dashboard."
  value       = grafana_dashboard.this.url
}

output "dashboard_uid" {
  description = "UID of the service's dashboard."
  value       = grafana_dashboard.this.uid
}
