output "dashboard_url" {
  description = "URL of the app's overview dashboard."
  value       = grafana_dashboard.this.url
}

output "dashboard_uid" {
  description = "UID of the app's overview dashboard."
  value       = grafana_dashboard.this.uid
}
