#!/usr/bin/env bash
# Print, for each release line that Mattermost still supports, its newest
# upstream release that build.sh can build (a Mostlymatter limitless tag for the
# version or its minor release) and that has a mattermost-team-edition image to
# test in, as a JSON array of {line, version, image}.
set -euo pipefail

mostlymatter=https://framagit.org/framasoft/framateam/mostlymatter.git
upstream=https://github.com/mattermost/mattermost.git
# Mattermost's server release table gives each release line the date its support ends.
table=https://raw.githubusercontent.com/mattermost/mattermost/master/docs/main/product-overview/mattermost-server-releases.mdx

lines=$(curl -fsSL "$table" | jq -Rsre --arg today "$(date -u +%F)" --arg table "$table" '
    split("\n")
    | map(capture("^\\| v(?<line>[0-9]+\\.[0-9]+) .*\\| (?<ends>[0-9]{4}-[0-9]{2}-[0-9]{2})[^|]*\\|\\s*$")
      | select(.ends >= $today) | .line)
    | if length > 0 then .[] else error("No supported release lines in \($table)") end
')

releases=$(git ls-remote --tags --refs "$upstream" 'v*' | sed 's#.*refs/tags/v##' |
  grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | sort -rV)
limitless=$(git ls-remote --tags --refs "$mostlymatter" 'v*-limitless' |
  sed -e 's#.*refs/tags/v##' -e 's/-limitless$//')

buildable() {
  grep -qxF "$1" <<<"$limitless" || awk -v p="${1%.*}." 'index($0, p) == 1 { found = 1 } END { exit !found }' <<<"$limitless"
}
image_digest() {
  curl -fsS "https://hub.docker.com/v2/repositories/mattermost/mattermost-team-edition/tags/$1" | jq -r '.digest // empty' || true
}

while read -r line; do
  while read -r v; do
    buildable "$v" || continue
    digest=$(image_digest "$v")
    [ -n "$digest" ] || continue
    jq -nc --arg l "$line" --arg v "$v" --arg i "mattermost/mattermost-team-edition:$v@$digest" \
      '{line: $l, version: $v, image: $i}'
    break
  done < <(awk -v p="$line." 'index($0, p) == 1' <<<"$releases")
done <<<"$lines" | jq -sc .
