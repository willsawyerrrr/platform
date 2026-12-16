# The org home dashboard: every app overview `grafana-app` creates, by its `app-overview` tag.
resource "grafana_dashboard" "home" {
  folder = grafana_folder.platform.uid
  config_json = jsonencode({
    uid           = "home"
    title         = "Home"
    timezone      = "browser"
    schemaVersion = 41
    panels = [{
      id      = 1
      type    = "dashlist"
      title   = "Apps"
      gridPos = { x = 0, y = 0, w = 24, h = 16 }
      options = {
        showSearch         = true
        showStarred        = false
        showRecentlyViewed = false
        showHeadings       = false
        tags               = ["app-overview"]
        query              = ""
        maxItems           = 100
        includeVars        = false
        keepTime           = false
      }
    }]
  })
}

# Sets only the home dashboard; theme, timezone and week start stay at their defaults.
resource "grafana_organization_preferences" "this" {
  home_dashboard_uid = grafana_dashboard.home.uid
}
