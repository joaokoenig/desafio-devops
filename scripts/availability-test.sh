#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# Identifica um worker que executa a aplicação.
label=app.kubernetes.io/name=whoami
kubectl -n whoami rollout status deployment/whoami --timeout=2m
kubectl -n whoami get pods -l "$label" -o wide
worker="$(kubectl -n whoami get pods -l "$label" -o jsonpath='{.items[0].spec.nodeName}')"
[[ "$worker" == k3d-desafio-devops-agent-* ]]

# Evacua apenas o WhoAmI e libera o worker ao sair do teste.
kubectl cordon "$worker"
trap 'kubectl uncordon "$worker" >/dev/null' EXIT
kubectl drain "$worker" --pod-selector="$label" --ignore-daemonsets --timeout=2m

# Aguarda duas réplicas prontas em workers distintos fora do nó evacuado.
deadline=$((SECONDS + 120))
while true; do
  ready_nodes="$(kubectl -n whoami get pods -l "$label" \
    -o 'jsonpath={range .items[*]}{.spec.nodeName}{" "}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' |
    awk -v drained="$worker" '$2 == "True" && $1 != drained {print $1}' | sort -u)"
  if [[ "$(awk 'NF {count++} END {print count+0}' <<<"$ready_nodes")" == 2 ]]; then
    break
  fi
  if ((SECONDS >= deadline)); then
    echo "Duas réplicas prontas em workers distintos não foram observadas." >&2
    exit 1
  fi
  sleep 2
done
# Confirma que a aplicação continua acessível por HTTPS.
kubectl -n whoami get pods -l "$label" -o wide
curl --fail --silent --show-error --max-time 5 \
  --resolve whoami.localhost:8443:127.0.0.1 \
  --cacert .local/whoami.crt https://whoami.localhost:8443/
