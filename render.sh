#!/usr/bin/env bash
# Prints every manifest that Argo CD would apply, to check or read before a merge.
set -euo pipefail
cd "$(dirname "$0")"

# Helm builds from an HTTPS repository only if it is on this list. Not on the list of the user.
HELM_REPOSITORY_CONFIG=$(mktemp)
export HELM_REPOSITORY_CONFIG
trap 'rm -f "$HELM_REPOSITORY_CONFIG"' EXIT
helm repo add traefik https://traefik.github.io/charts >&2
helm repo add external-secrets https://charts.external-secrets.io >&2
helm repo add airflow https://airflow.apache.org >&2
helm repo add flink-operator https://downloads.apache.org/flink/flink-kubernetes-operator-1.16.1/ >&2

for directory in bootstrap/applications platform/*/; do
  directory=${directory%/}
  echo "---"
  if [ -f "$directory/Chart.yaml" ]; then
    helm dependency build "$directory" >&2
    helm template "$(basename "$directory")" "$directory" --include-crds
  elif [ -f "$directory/kustomization.yaml" ]; then
    kubectl kustomize "$directory"
  else
    for file in "$directory"/*.yaml; do echo "---"; cat "$file"; done
  fi
done
