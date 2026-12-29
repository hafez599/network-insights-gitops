# Network Insights GitOps

This repo runs the Network Insights platform on a local Kubernetes cluster. The
platform predicts whether a mobile network session is likely to drop.

Terraform creates the cluster and installs Argo CD. Argo CD then deploys
everything else from this repo. The application code, model training and CI are
in [network-insights-app](https://github.com/hafez599/network-insights-app).

![Animated architecture diagram: user request path, Argo CD deployment and monitoring](docs/architecture.gif)

A high-resolution still version is in [docs/architecture.png](docs/architecture.png).

- [How it works](#how-it-works)
- [How to run it](#how-to-run-it)
- [Day-to-day changes](#day-to-day-changes)
- [Design decisions](#design-decisions)
- [Known limits](#known-limits)
- [Troubleshooting](#troubleshooting)

## How it works

**User request**

1. The browser opens `http://localhost:8080`, which kind maps to NodePort `30080`.
2. NGINX Gateway Fabric receives the request and applies the `web` HTTPRoute.
3. `/` goes to the web page. `/predict`, `/stats` and `/health` go to FastAPI.
4. FastAPI answers with the model it loaded from MLflow at startup.

**Deployment**

1. A push to `main` in the app repo builds an image and pushes it to GHCR.
2. The same workflow commits the new image tag to `apps/*/overlays/local` here.
3. Argo CD sees the commit and rolls out the new version.

### Ports

| Component | Open on your machine | NodePort | Service | Pod |
|---|---|---:|---:|---:|
| Gateway (the app) | <http://localhost:8080> | 30080 | 80 | 80 |
| MLflow | <http://localhost:5000> | 30500 | 5000 | 5000 |
| Grafana | <http://localhost:3000> | 30030 | 80 | 3000 |
| Prometheus | <http://localhost:9090> | 30090 | 9090 | 9090 |
| Web page (Nginx) | through the gateway | | 80 | 8080 |
| FastAPI | through the gateway | | 8000 | 8000 |
| Jaeger | with a port-forward | | 16686 (UI), 4318 (traces) | 16686, 4318 |
| Argo CD | with a port-forward | | 80 / 443 | 8080 |

### Repository layout

| Path | Contents |
|---|---|
| `terraform/` | kind cluster, namespaces, Grafana secret, Argo CD and the root app |
| `argocd/` | One Argo CD `Application` per component |
| `apps/` | Kustomize manifests for the API, the web page, Jaeger and the MLflow NodePort |
| `charts/` | Local copies of the MLflow and NGINX Gateway Fabric Helm charts |
| `gateway-api/` | Gateway API CRDs |
| `docs/` | Architecture diagram |

## How to run it

### 1. Check the prerequisites

- Docker, running
- Terraform 1.5 or later
- `kubectl`
- Python 3.13 and Git, to train the model
- Free local ports: `8080`, `5000`, `3000` and `9090`

### 2. Create the cluster

```bash
git clone https://github.com/hafez599/network-insights-gitops.git
cd network-insights-gitops/terraform

cat > terraform.tfvars <<'EOF'
gitops_repo_url  = "https://github.com/hafez599/network-insights-gitops"
grafana_password = "choose-a-password"
EOF

terraform init
terraform apply
```

`terraform.tfvars` is ignored by Git, so the password is not committed.

### 3. Watch Argo CD deploy the apps

```bash
kubectl config use-context kind-insights
kubectl -n argocd get applications -w
```

Wait until `mlflow` is `Healthy`. **The `api` pods keep restarting at this
point.** This is expected on a new cluster, because the API needs a model and
MLflow is still empty.

### 4. Train the first model

Skip this step if you are rebuilding the cluster and already have a trained
model. MLflow keeps its data on your machine, so the API loads it again.

In another folder:

```bash
git clone https://github.com/hafez599/network-insights-app.git
cd network-insights-app

python3.13 -m venv .venv
source .venv/bin/activate
pip install -r training/requirements.txt

python training/generate_data.py --out data/sessions.csv
MLFLOW_TRACKING_URI=http://localhost:5000 python training/train.py --data data/sessions.csv
```

The script prints the registered version. On a new cluster this is version `1`,
which matches `MODEL_VERSION=1` in this repo.

Restart the API pods so they load the model now instead of waiting for the next
retry:

```bash
kubectl -n insights delete pod -l app=api
kubectl -n insights rollout status deployment/api
```

### 5. Check that it works

Open <http://localhost:8080> and submit the form, or call the API:

```bash
curl http://localhost:8080/health

curl http://localhost:8080/predict \
  -H 'Content-Type: application/json' \
  -d '{"region":"cairo","operator":"operator_a","latency_ms":80,"throughput":20}'
```

Example response (the probability depends on your trained model):

```json
{"drop_probability":0.0222,"dropped":false,"model_version":"1"}
```

### 6. Open the dashboards

**Grafana:** open <http://localhost:3000> and log in as `admin` with the
`grafana_password` you chose.

**Prometheus:** open <http://localhost:9090> and try this query for the API
request rate:

```promql
sum by (path, status) (rate(http_requests_total{namespace="insights"}[5m]))
```

**Jaeger:** make a prediction first, then start a port-forward and open
<http://localhost:16686>. Choose the service `network-api` and click **Find
Traces**. A `POST /predict` trace shows the total request time and the time spent
in the model (`model.predict`).

```bash
kubectl -n monitoring port-forward svc/jaeger 16686:16686
```

**Argo CD:** get the password, start a port-forward, then open
<https://localhost:8081> and log in as `admin`. The browser warns about the
self-signed certificate.

```bash
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d; echo
kubectl -n argocd port-forward svc/argocd-server 8081:443
```

### 7. Clean up

```bash
cd network-insights-gitops/terraform
terraform destroy
```

This deletes the cluster, including its metrics and traces. **Your models are
kept** in `~/.local/share/network-insights/mlflow` and are used again by the next
`terraform apply`. To start with an empty MLflow, delete that folder after
`terraform destroy`.

To keep the data somewhere else, set `mlflow_data_dir` in `terraform.tfvars`. The
folder must be writable by user ID `1000`, which MLflow runs as.

## Day-to-day changes

All changes go through Git. Argo CD reverts manual changes to the resources it
manages.

| Goal | What to do |
|---|---|
| Release new code | Push to `main` in the app repo. CI updates the image tag here. |
| Use a new model | Train it, then change `MODEL_VERSION` in `apps/api/overlays/local/kustomization.yaml`. |
| Roll back | `git revert` the commit that changed the image tag or model version. |
| Add a component | Add an `Application` file to `argocd/`. |

To run this from your own fork, change `repoURL` in the `argocd/*.yaml` files and
`gitops_repo_url` in `terraform.tfvars`. For CI, add a `GITOPS_TOKEN` secret to
your app repo with write access to this one.

## Design decisions

### Platform

| Decision | Why | Trade-off |
|---|---|---|
| **kind for the cluster** | Real Kubernetes on a laptop, with no cloud account or cost. | One node, so there is no real high availability. |
| **Terraform only for the bootstrap** | It creates the cluster, namespaces, Grafana secret and Argo CD. Argo CD owns the rest, so two tools never manage the same resource. | There are two tools to learn. |
| **Separate app and GitOps repos** | Code history stays apart from deployment history, and CI needs no access to the cluster. | CI needs a token to push here. |
| **Argo CD app of apps** | Terraform installs one root app, which creates all the others from `argocd/`. | A bad commit to `main` is deployed automatically. |
| **Auto sync, self heal and retries** | The cluster keeps matching Git. Retries let apps wait for CRDs that other apps install. | The first sync can show temporary errors. |
| **Kustomize for our apps, Helm for third-party tools** | Our manifests stay plain YAML, and we reuse maintained charts for complex tools. | There are two templating styles. |
| **Local copies of some charts and CRDs** | Versions are fixed and changes can be reviewed in Git. | Upgrades are manual. The Prometheus chart still comes from its public repo, pinned to `96.11.0`. |

### Traffic

| Decision | Why | Trade-off |
|---|---|---|
| **Gateway API instead of Ingress** | It is the newer Kubernetes standard, and path routing needs no controller-specific annotations. | It needs extra CRDs. |
| **Path routing at the gateway** | API calls go straight to FastAPI instead of passing through the web Nginx. Page and API share one address, so CORS is not needed. | The page cannot call the API without the gateway. |
| **Only three API paths are exposed** | `/metrics` stays inside the cluster, where Prometheus reads it. | Each new endpoint must be added to the HTTPRoute. |
| **NodePort with kind port mappings** | Fixed local addresses, with no load balancer or port-forward. They listen on `127.0.0.1` only. | This suits local use only. |

### Application and model

| Decision | Why | Trade-off |
|---|---|---|
| **Images tagged with the commit SHA** | Every running image can be traced to its code, and rollback is a Git revert. | Every release adds a commit here. |
| **Model version set in Git** | A model change is reviewed and rolled back like code. Kustomize adds a hash to the ConfigMap name, so a new version triggers a rollout. | Promoting a model is a manual step. |
| **Model loaded from MLflow at startup** | Changing the model does not need a new image. | The API cannot start if MLflow or the model is missing. |
| **Two replicas and safe rollouts** | `maxUnavailable: 0`, readiness checks and an API PodDisruptionBudget keep the service available during updates. | It uses more memory. |
| **MLflow with SQLite and a 2 Gi volume** | It is simple and needs no database server. | It is limited to one replica. |
| **MLflow data in a folder on the host** | The cluster can be destroyed and rebuilt without losing models. | The data is tied to one machine and is not backed up. |

### Monitoring

| Decision | Why | Trade-off |
|---|---|---|
| **kube-prometheus-stack** | One chart provides Prometheus, Grafana, Alertmanager and cluster dashboards. | It is heavy for a laptop. |
| **ServiceMonitor next to the API manifests** | The API declares how it is scraped, so Prometheus config does not change. | It depends on the Prometheus CRDs. |
| **OpenTelemetry for tracing** | It is a vendor-neutral standard, so the trace backend can change without changing the API code. | It adds three Python packages. |
| **API sends traces straight to Jaeger** | One small service is enough for one traced app, with no separate collector. | Traces are in memory and are lost when the Jaeger pod restarts. |
| **Health checks and metrics are not traced** | Frequent probes would hide the real `/predict` traces. | Problems in those endpoints do not appear in Jaeger. |
| **Some control plane monitors disabled** | It avoids false alerts for components that kind does not expose to Prometheus by default. | Those components are not monitored. |

## Known limits

This setup is for local use. Before production, I would change these:

- **Encryption and login:** add TLS at the gateway, and authentication for the API, MLflow and Prometheus.
- **Secrets:** the Grafana password is stored in the local Terraform state. Use a secret manager and remote, encrypted state.
- **MLflow storage:** move to PostgreSQL and object storage, with backups.
- **Availability:** use several nodes and add autoscaling for the API.
- **Environments:** there is only a `local` overlay. Add staging and production, with approval before production.
- **Tracing:** store traces in a database and sample them instead of keeping every one.
- **Monitoring:** add a Grafana dashboard and alerts for the API, and track model drift.

## Troubleshooting

| Problem | What to check |
|---|---|
| `api` pods keep restarting | Run `kubectl -n insights logs -l app=api`. Usually the model version in `MODEL_VERSION` does not exist in MLflow yet. |
| An app is `OutOfSync` or `Degraded` | Run `kubectl -n argocd describe application <name>`. On a new cluster, give the retries a few minutes. |
| An app stopped retrying | Open Argo CD and click **Sync** on that app. |
| `terraform apply` fails on a port | Another program uses `8080`, `5000`, `3000` or `9090`. Stop it and apply again. |
| The page opens but Predict fails | Check `curl http://localhost:8080/health` and the `api` pods. |
| `terraform apply` fails with `dial tcp [::1]:80` | A change to the kind settings replaces the cluster. Run `terraform destroy -refresh=false`, then `terraform apply`. |
| MLflow cannot write to its database | Check that user ID `1000` owns the folder: `ls -ldn ~/.local/share/network-insights/mlflow`. |
| `kubectl` cannot find the context | Install the `kind` CLI, then run `kind export kubeconfig --name insights`. |
