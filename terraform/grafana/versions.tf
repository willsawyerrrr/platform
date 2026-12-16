terraform {
  required_version = "~> 1.17"

  cloud {
    organization = "willsawyerrrr-dev"

    workspaces {
      name = "platform-grafana"
    }
  }

  required_providers {
    grafana = {
      source  = "grafana/grafana"
      version = "~> 5.3"
    }
  }
}

# `auth` comes from `GRAFANA_AUTH` and `cloud_access_policy_token` from `GRAFANA_CLOUD_ACCESS_POLICY_TOKEN`.
provider "grafana" {
  url      = "https://willsawyerrrrdev.grafana.net"
  stack_id = local.stack_id
}
