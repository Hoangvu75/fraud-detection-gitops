# Fraud Detection GitOps

Desired state of the Kubernetes cluster that runs the learning project for real-time card fraud
detection. Argo CD syncs this repository; nobody applies manifests by hand.

## Start

The platform comes first. In
[fraud-detection-terraform](https://github.com/Hoangvu75/fraud-detection-terraform):

```sh
./floci/up.sh
```

Then, in this repository:

```sh
./bootstrap/up.sh
```

The script installs only what Argo CD itself needs, then Argo CD takes over and installs everything
in `bootstrap/applications/`, wave by wave. Requires kubectl and Helm 3. `kubectl` uses
`~/.kube/fraud`.

## Pages

Open <http://argocd.localhost> and log in as `admin` with this password:

```sh
kubectl --kubeconfig ~/.kube/fraud --context fraud -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d; echo
```

Open <http://mlflow.localhost>. Scores and the model registry are in RDS, files in the bucket
`fraud-mlflow`. The database is not in this repository: Terraform creates it.

## Layout

| Path | Contents |
|---|---|
| `bootstrap/up.sh` | Hands the cluster over to Argo CD |
| `bootstrap/root.yaml` | The one Application applied by hand. It installs the others |
| `bootstrap/applications/` | One Application per component, with its sync wave |
| `platform/<component>/` | What that Application installs: a Helm chart with its values, or plain manifests |
| `render.sh` | Prints every manifest Argo CD would apply. CI checks its output |

| Wave | Component | Why then |
|---|---|---|
| 0 | Gateway API definitions | Traefik and every route need them |
| 1 | Traefik and Gateway `public` | Routes are healthy only once a Gateway accepts them |
| 2 | External Secrets, with store `aws` | MLflow reads its database address through it |
| 3 | Argo CD | It manages itself, so an upgrade is a commit |
| 4 | MLflow | Needs the Gateway and the database secret |

## Change something

- **Upgrade a chart:** change the version in `platform/<component>/Chart.yaml`, then run
  `helm dependency update platform/<component>`. Commit `Chart.lock` too.
- **Add a component:** add `platform/<component>/`, and an Application in `bootstrap/applications/`.
- **Reach a service from the browser:** add an HTTPRoute to the Gateway `public` in the namespace
  `gateway`, with a hostname that ends in `.localhost`.

Changes made with `kubectl` are undone by Argo CD within seconds.

## Rules

- **No secrets here**, not even encrypted ones. They live in Secrets Manager and reach the cluster
  through External Secrets. The emulator keys `test` are public, and are not secrets.
