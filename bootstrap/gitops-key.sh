#!/usr/bin/env bash
# Makes the key with which the nightly training pushes its proposal to this repository.
# It can only push branches: a ruleset on GitHub lets main change through pull requests only.
set -euo pipefail

for tool in ssh-keygen gh jq aws; do
  command -v "$tool" >/dev/null || { echo "missing: $tool" >&2; exit 1; }
done

: "${AWS_ENDPOINT_URL:?source floci/env.sh first}" "${AWS_REGION:?source floci/env.sh first}"
: "${AWS_ACCESS_KEY_ID:?source floci/env.sh first}" "${AWS_SECRET_ACCESS_KEY:?source floci/env.sh first}"

secrets() {
  aws --endpoint-url "$AWS_ENDPOINT_URL" --region "$AWS_REGION" secretsmanager "$@"
}

keys=repos/Hoangvu75/fraud-detection-gitops/keys
title="airflow nightly training"
secret=fraud/gitops-key

umask 077
directory=$(mktemp -d)
trap 'rm -rf "$directory"' EXIT

ssh-keygen -q -t ed25519 -N '' -C airflow -f "$directory/id_ed25519"
gh api meta | jq -er '
  first(.ssh_keys[] | select(startswith("ssh-ed25519 "))) | "github.com " + .
' > "$directory/known_hosts"

jq -n --rawfile id_ed25519 "$directory/id_ed25519" --rawfile known_hosts "$directory/known_hosts" \
  '{id_ed25519: $id_ed25519, known_hosts: $known_hosts}' > "$directory/secret.json"

if secrets describe-secret --secret-id "$secret" >/dev/null 2>&1; then
  save=(put-secret-value --secret-id "$secret")
else
  save=(create-secret --name "$secret")
fi

gh api --paginate "$keys" | jq -r --arg title "$title" \
  '.[] | select(.title == $title) | .id' > "$directory/old-ids"
new_id=$(gh api --method POST "$keys" -f title="$title" -F "key=@$directory/id_ed25519.pub" \
  -F read_only=false --jq '.id')

# Keep the previous key working if Floci cannot store its replacement.
if ! secrets "${save[@]}" --secret-string "file://$directory/secret.json" >/dev/null; then
  gh api --method DELETE "$keys/$new_id" --silent
  exit 1
fi

while read -r id; do
  gh api --method DELETE "$keys/$id" --silent
done < "$directory/old-ids"

echo "Registered the Airflow deploy key, saved $secret in Floci and revoked any previous keys named '$title'."
