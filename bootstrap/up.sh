#!/usr/bin/env bash
# Hands the existing cluster over to Argo CD.
#
# Only what Argo CD itself needs is installed here: the Gateway API definitions, and Argo CD.
# It is rendered from the same files that Argo CD syncs afterwards, so every version is written down once.
set -euo pipefail
cd "$(dirname "$0")/.."

for tool in kubectl helm; do
  command -v "$tool" >/dev/null || { echo "missing: $tool (see README.md)" >&2; exit 1; }
done

# Always this cluster, whatever the current context is
kubectl() { command kubectl --kubeconfig "$HOME/.kube/fraud" --context fraud "$@"; }

apply() {
  # The server side keeps no copy of large manifests in an annotation, which has a size limit
  kubectl apply --server-side --force-conflicts "$@" >/dev/null
}

install_chart() {
  local name=$1 namespace=$2
  helm dependency build "platform/$name" >/dev/null
  # Rendered, not installed: a Helm release would be a second owner next to Argo CD
  helm template "$name" "platform/$name" --namespace "$namespace" --include-crds \
    --kube-version "$(kubectl get nodes -o 'jsonpath={.items[0].status.nodeInfo.kubeletVersion}')" |
    apply -f -
}

step() { printf '\n==> %s\n' "$*"; }

step "API server"
# Without an answer from the API server, the next step would fail halfway
for _ in {1..60}; do
  kubectl get --raw /readyz >/dev/null 2>&1 && break
  sleep 2
done
kubectl get --raw /readyz >/dev/null

if kubectl get application root --namespace argocd >/dev/null 2>&1; then
  echo "Argo CD manages this cluster already: change it through Git"
else
  step "Gateway API definitions"
  apply -k platform/gateway-api

  step "Argo CD"
  kubectl create namespace argocd --dry-run=client -o yaml | apply -f -
  # Its custom resources have to be known before anything can use them
  install_chart argocd argocd
  kubectl wait crd/applications.argoproj.io --for condition=Established --timeout 1m
  kubectl rollout status deployment/argocd-server deployment/argocd-repo-server \
    --namespace argocd --timeout 10m

  step "Hand over to Argo CD"
  apply -f bootstrap/root.yaml
fi

step "Applications"
# MLflow comes last, so once it exists all the others do too
until kubectl get application mlflow --namespace argocd >/dev/null 2>&1; do sleep 4; done
kubectl wait applications --all --namespace argocd --for jsonpath='{.status.health.status}'=Healthy --timeout 10m

echo "Open http://argocd.localhost and http://mlflow.localhost"
echo "The first admin password:"
echo "kubectl --kubeconfig ~/.kube/fraud --context fraud -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo"
