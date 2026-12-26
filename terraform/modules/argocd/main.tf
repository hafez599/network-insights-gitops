resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true
  chart            = "${path.root}/charts/argo-cd-10.20.14.tgz"
  timeout          = 600

  # Turn off what this project does not use, to save memory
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

resource "helm_release" "root_app" {
  name      = "root-app"
  namespace = helm_release.argocd.namespace
  chart     = "${path.root}/charts/argocd-apps-2.0.10.tgz"

  values = [yamlencode({
    applications = {
      root = {
        namespace = "argocd"
        project   = "default"
        source = {
          repoURL        = var.gitops_repo_url
          targetRevision = "main"
          path           = "argocd"
        }
        destination = {
          server    = "https://kubernetes.default.svc"
          namespace = "argocd"
        }
        syncPolicy = {
          automated = { prune = true, selfHeal = true }
        }
      }
    }
  })]
}