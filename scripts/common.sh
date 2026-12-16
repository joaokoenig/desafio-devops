#!/usr/bin/env bash
# Interrompe a execução em erros, variáveis indefinidas ou falhas em pipelines.
set -euo pipefail

# Usa a raiz do projeto e o kubeconfig local em todos os scripts.
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export KUBECONFIG="$PWD/.local/kubeconfig"
