#!/usr/bin/env bash
# Opens local ports for the services that have no fixed port on localhost.
# Reconnects when a pod restarts. Press Ctrl+C to stop all of them.
set -u
CONTEXT="${KUBE_CONTEXT:-kind-insights}"

forward() { # namespace service local:remote
  local pid=""
  trap '[ -n "$pid" ] && kill "$pid" 2>/dev/null; exit 0' TERM INT
  while true; do
    kubectl --context "$CONTEXT" -n "$1" port-forward "svc/$2" "$3" >/dev/null 2>&1 &
    pid=$!
    wait "$pid"
    sleep 3
  done
}

pids=()
forward argocd     argocd-server                      8081:443    & pids+=($!)
forward monitoring jaeger                             16686:16686 & pids+=($!)
forward monitoring kube-prometheus-stack-alertmanager 9093:9093   & pids+=($!)
forward insights   api                                8000:8000   & pids+=($!)
trap 'kill "${pids[@]}" 2>/dev/null; wait; exit 0' INT TERM

cat <<'EOF'
Port-forwards (this script):
  Argo CD       https://localhost:8081   user: admin
  Jaeger        http://localhost:16686
  Alertmanager  http://localhost:9093
  API docs      http://localhost:8000/docs

Always open (kind port mappings):
  App           http://localhost:8080
  MLflow        http://localhost:5000
  Grafana       http://localhost:3000    user: admin
  Prometheus    http://localhost:9090

Press Ctrl+C to stop.
EOF
wait
