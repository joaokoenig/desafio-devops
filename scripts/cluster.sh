#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

case "${1:-}" in
  up)
    # Restringe o acesso aos arquivos locais e prepara o diretório.
    umask 077
    mkdir -p .local
    # Cria o cluster se necessário ou inicia o cluster existente.
    clusters="$(k3d cluster list --no-headers)"
    if ! awk '$1 == "desafio-devops" { found = 1 } END { exit !found }' <<< "$clusters"; then
      k3d cluster create --config config/k3d/cluster.yaml --timeout 5m
    else
      echo "Reutilizando desafio-devops. Para aplicar mudanças no YAML do cluster, use make down e depois make up."
      k3d cluster start desafio-devops --timeout 5m
    fi
    # Atualiza o kubeconfig local e aguarda todos os nós ficarem prontos.
    k3d kubeconfig get desafio-devops > .local/kubeconfig.tmp
    mv .local/kubeconfig.tmp "$KUBECONFIG"
    kubectl wait --for=condition=Ready --timeout=5m node \
      k3d-desafio-devops-server-0 k3d-desafio-devops-agent-{0,1,2}
    ;;
  down)
    # Remove o cluster e seus arquivos de acesso locais.
    k3d cluster delete desafio-devops
    rm -f .local/kubeconfig .local/kubeconfig.tmp
    ;;
  *)
    echo "Uso: $0 up|down" >&2
    exit 2
    ;;
esac
