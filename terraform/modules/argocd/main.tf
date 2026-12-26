resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "10.20.14"
  timeout          = 600

  # Turn off what this project does not use, to save memory
  values = [yamlencode({
    dex            = { enabled = false }
    notifications  = { enabled = false }
    applicationSet = { replicas = 0 }
  })]
}

# Root application: ArgoCD reads every Application in the repo's argocd/ folder
resource "helm_release" "root_app" {
  name       = "root-app"
  namespace  = helm_release.argocd.namespace
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = "2.0.10"

    values = [yamlencode({
    dex            = { enabled = false }
    notifications  = { enabled = false }
    applicationSet = { replicas = 0 }

    configs = {
      params = {
        "controller.repo.server.timeout.seconds" = "300"
        "server.repo.server.timeout.seconds"     = "300"
      }
    }
    repoServer = {
      env = [
        { name = "ARGOCD_EXEC_TIMEOUT", value = "300s" },
        { name = "ARGOCD_GIT_REQUEST_TIMEOUT", value = "120s" }
      ]
    }
  })]
}