data "helm_template" "concourse" {
  name        = "concourse"
  repository  = "https://concourse-charts.storage.googleapis.com/"
  chart       = "concourse"
  version     = var.concourse_helm_version
  values      = [file("files/${var.gke_workers_pool_machine_type}.yml")]

  # Provider version selected expects 'set' as an argument list of maps
  set = concat([
    {
      name  = "concourse.web.externalUrl"
      value = "https://${var.load_balancer_dns}"
    },
    {
      name  = "web.service.api.loadBalancerIP"
      value = var.load_balancer_ip
    },
    {
      name  = "concourse.web.auth.mainTeam.github.team"
      value = var.concourse_github_mainTeam
    },
    {
      name  = "concourse.web.auth.mainTeam.github.user"
      value = var.concourse_github_mainTeamUser
    },
    {
      # For security reasons, remove any local users
      name  = "concourse.web.auth.mainTeam.localUser"
      value = ""
    },
    {
      name  = "concourse.web.containerPlacementStrategy"
      value = var.concourse_container_placement_strategy
    },
    {
      name  = "worker.replicas"
      value = var.gke_workers_pool_node_count
    },
    {
      name  = "worker.resources.requests.memory"
      value = var.gke_workers_min_memory
    },
    {
      # Give retiring workers time to finish running builds before they are killed.
      # GKE respects terminationGracePeriodSeconds for up to one hour during node pool resizes.
      name  = "worker.terminationGracePeriodSeconds"
      value = 3600
    },
    {
      name  = "web.replicas"
      value = var.gke_default_pool_node_count
    },
    {
      name  = "concourse.worker.runtime"
      value = "containerd"
    }
  ], var.concourse_max_days_to_retain_build_logs != null ? [
    {
      name  = "concourse.web.maxDaysToRetainBuildLogs"
      value = var.concourse_max_days_to_retain_build_logs
    }
  ] : [], var.concourse_max_build_logs_to_retain != null ? [
    {
      name  = "concourse.web.maxBuildLogsToRetain"
      value = var.concourse_max_build_logs_to_retain
    }
  ] : [], var.concourse_enable_redact_secrets != null ? [
    {
      name  = "concourse.web.enableRedactSecrets"
      value = var.concourse_enable_redact_secrets
    }
  ] : [])
}

data "carvel_ytt" "concourse_app" {

  files = [ "files/config/concourse" ]

  config_yaml = data.helm_template.concourse.manifest

  values = {
    "google.project_id"  = var.project
    "google.region"      = var.region
    "workers_max_memory" = var.gke_workers_max_memory
  }
}

resource "carvel_kapp" "concourse_app" {
  app          = "concourse-app"
  namespace    = "concourse"
  config_yaml  = data.carvel_ytt.concourse_app.result
  diff_changes = true

  # deploy {
  #   raw_options = ["--dangerous-override-ownership-of-existing-resources"]
  # }

#   delete {
#     # WARN: if you change delete options you have to run terraform apply first.
#     raw_options = ["--filter={\"and\":[{\"not\":{\"resource\":{\"kinds\":[\"Namespace\"]}}}]}"]
#   }

  depends_on = [kubernetes_secret_v1.github_oauth, carvel_kapp.credhub_uaa]
}

