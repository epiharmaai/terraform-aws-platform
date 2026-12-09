#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp tests/plan-format-fixture/main.tf "$tmp/main.tf"
terraform -chdir="$tmp" init -backend=false -input=false -no-color >&2
terraform -chdir="$tmp" plan -refresh=false -input=false -no-color -out="$tmp/demo.tfplan" >&2
terraform -chdir="$tmp" show -json "$tmp/demo.tfplan" > "$tmp/demo.json"
python3 -m scripts.plan_policy "$tmp/demo.json"
