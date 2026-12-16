#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

umask 077
# Gera um certificado TLS se estiver ausente ou próximo do vencimento.
if ! openssl x509 -in .local/whoami.crt -checkend 86400 -noout >/dev/null 2>&1 ||
  [[ ! -s .local/whoami.key ]]; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 30 \
    -config config/tls.cnf -keyout .local/whoami.key -out .local/whoami.crt
fi

# Cria o namespace e aplica o Secret TLS.
kubectl apply -f kubernetes/application/namespace.yaml
kubectl -n whoami create secret tls whoami-tls \
  --cert=.local/whoami.crt --key=.local/whoami.key \
  --dry-run=client -o yaml | kubectl apply --server-side -f -

# Disponibiliza a configuração do Traefik ao servidor k3s.
manifest_dir=/var/lib/rancher/k3s/server/manifests/custom
docker exec k3d-desafio-devops-server-0 mkdir -p "$manifest_dir"
docker cp config/k3d/traefik-config.yaml "k3d-desafio-devops-server-0:$manifest_dir/traefik-config.yaml"

# Aguarda o CRD e aplica a configuração do Traefik.
kubectl wait --for=create crd/helmchartconfigs.helm.cattle.io --timeout=90s
kubectl wait --for=condition=Established crd/helmchartconfigs.helm.cattle.io --timeout=90s
kubectl apply -f config/k3d/traefik-config.yaml

# Aguarda o Traefik com a política de tráfego, porta e afinidade esperadas.
kubectl -n kube-system wait --for=create deployment/traefik --timeout=3m
kubectl -n kube-system wait --for=create service/traefik --timeout=3m
kubectl -n kube-system wait --for=jsonpath='{.spec.externalTrafficPolicy}'=Local service/traefik --timeout=3m
kubectl -n kube-system wait --for=jsonpath='{.spec.ports[?(@.name=="websecure")].nodePort}'=30443 service/traefik --timeout=3m
kubectl -n kube-system wait --for=jsonpath='{.spec.template.spec.affinity.nodeAffinity.requiredDuringSchedulingIgnoredDuringExecution.nodeSelectorTerms[0].matchExpressions[0].key}'=node-role.kubernetes.io/control-plane deployment/traefik --timeout=3m
kubectl -n kube-system rollout status deployment/traefik --timeout=3m

# Atualiza o template do balanceador e regenera sua configuração.
docker cp config/k3d/nginx.tmpl k3d-desafio-devops-serverlb:/etc/confd/templates/nginx.tmpl
docker exec k3d-desafio-devops-serverlb confd -onetime -backend file -file /etc/confd/values.yaml

# Aplica os recursos da aplicação e aguarda o deployment.
kubectl apply -f kubernetes/application/
kubectl -n whoami rollout status deployment/whoami --timeout=3m
