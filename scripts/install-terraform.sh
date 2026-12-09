#!/usr/bin/env bash
# Package hash is pinned in source instead of trusting a dynamically downloaded checksum.
set -euo pipefail
version=1.14.6
sha256=364c6ee08b0cb8fcbb28a115aacb2aa48e88abc56c149170bd65c2f75d98ea8d
dest="${1:?Supply an installer destination}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
base="terraform_${version}_linux_amd64.zip"
curl --fail --silent --show-error --retry 2 --connect-timeout 10 --max-time 120 \
  "https://releases.hashicorp.com/terraform/${version}/$base" -o "$tmp/$base"
(cd "$tmp" && printf '%s  %s\n' "$sha256" "$base" | sha256sum --check)
unzip -o -j "$tmp/$base" terraform -d "$tmp" >/dev/null
install -m 0755 -D "$tmp/terraform" "$dest/terraform"
"$dest/terraform" version
