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

After `./bootstrap/up.sh`, run `source ../fraud-detection-terraform/floci/env.sh` and then
`./bootstrap/gitops-key.sh` to register Airflow's deploy key and store it in Floci.

## Pages

| Page | What it shows | How to log in |
|---|---|---|
| <http://argocd.localhost> | Sync of this repository | `admin` and the password below |
| <http://mlflow.localhost> | Scores and the model registry in RDS, files in `fraud-mlflow` | No login |
| <http://dbx.localhost> | RDS, DynamoDB, the Iceberg tables on S3, and Kafka, all read-only | The password below |
| <http://feast.localhost> | The feature registry | No login |
| <http://architecture.localhost> | The diagrams of the project | No login |
| <http://airflow.localhost> | DAGs that train the model, and the logs of their tasks | `admin` and the password below |
| <http://flink.localhost> | The streaming job that counts card payments and writes them to the lake | No login |
| <http://flink-decisions.localhost> | The streaming job that copies decisions and confirmations to the lake | No login |
| <http://decision.localhost> | Every payment as it is answered, and a form to swipe a card by hand | No login |

```sh
kubectl --kubeconfig ~/.kube/fraud --context fraud -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d; echo
kubectl --kubeconfig ~/.kube/fraud --context fraud -n dbx get secret login \
  -o jsonpath='{.data.password}' | base64 -d; echo
kubectl --kubeconfig ~/.kube/fraud --context fraud -n airflow get secret login \
  -o jsonpath='{.data.password}' | base64 -d; echo
```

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
| 2 | External Secrets, with store `aws` | The other components read secrets through it |
| 2 | Flink Kubernetes Operator | Streaming needs its definitions |
| 2 | SageMaker controller | Decision needs its definitions |
| 3 | Argo CD | It manages itself, so an upgrade is a commit |
| 4 | MLflow | Needs the Gateway and the database secret |
| 4 | DBX | Needs the Gateway and the secrets of RDS, Kafka and its login |
| 4 | Feast | Needs the Gateway and the Kafka secret |
| 4 | Architecture | Needs the Gateway |
| 4 | Airflow | Needs the Gateway and the secrets of RDS and its login |
| 5 | Streaming | Needs the operator, the Kafka secret, and the Gateway |
| 5 | Decision | Needs the Gateway, the SageMaker controller, and the feature store |
| 6 | Simulator | Needs the Kafka secret and the decision API |

## Choose another model

When nightly training finds a better model, Airflow's `propose` step pushes the new model version
to the `model/next` branch.
A GitHub Action opens or updates a pull request to `main` for a person to review and merge.

To choose a model by hand, edit `model` in `platform/decision/values.yaml`.
After the merge, Argo CD makes the new endpoint and moves the API to it.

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
