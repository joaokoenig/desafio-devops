#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# Verifica a resposta HTTPS usando o certificado local.
response="$(curl --fail --silent --show-error --max-time 5 \
  --retry 10 --retry-delay 1 --retry-all-errors \
  --resolve whoami.localhost:8443:127.0.0.1 \
  --cacert .local/whoami.crt https://whoami.localhost:8443/)"
[[ "$response" == *"Hostname:"* ]]
printf '%s\n' "$response"

# Cria um Pod temporário e o remove ao sair do teste.
probe="network-check-$$"
kubectl -n default run "$probe" --image=curlimages/curl:8.12.1 \
  --restart=Never --command -- sleep 180
trap 'kubectl -n default delete pod "$probe" --ignore-not-found --wait=false >/dev/null' EXIT
kubectl -n default wait --for=condition=Ready "pod/$probe" --timeout=2m

# Confirma que o Pod consegue acessar a API do Kubernetes.
kubectl -n default exec "$probe" -- curl --silent --show-error --max-time 5 \
  --cacert /var/run/secrets/kubernetes.io/serviceaccount/ca.crt \
  https://kubernetes.default.svc/version --output /dev/null

# Obtém o IP do Service para testar o bloqueio de acesso direto.
target="$(kubectl -n whoami get service whoami -o jsonpath='{.spec.clusterIP}')"
# A política pode recusar a conexão (7) ou causar timeout (28).
kubectl -n default exec "$probe" -- sh -c '
  code=0
  curl --silent --max-time 4 --output /dev/null "$1" || code=$?
  case "$code" in
    7|28) ;;
    *) echo "Esperava bloqueio no acesso direto. Código do curl: $code" >&2; exit 1 ;;
  esac
' sh "http://$target/"
echo "HTTPS verificado e acesso direto ao Service bloqueado."
