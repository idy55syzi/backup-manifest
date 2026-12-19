#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
MANIFEST="$REPO_ROOT/bin/manifest"
TMP=$(mktemp -d "${TMPDIR:-/tmp}/manifest-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT

fail=0
ok() { printf 'ok - %s\n' "$1"; }
bad() { printf 'not ok - %s\n' "$1"; fail=$((fail + 1)); }

mkdir -p "$TMP/home/notes" "$TMP/home/.cache"
printf 'alpha\n' > "$TMP/home/notes/a.txt"
printf 'beta\n' > "$TMP/home/notes/b.txt"
printf 'junk\n' > "$TMP/home/.cache/skip.txt"

cat > "$TMP/cfg.yml" <<EOF
root: "$TMP/home"
algorithm: sha256
output: "$TMP/out/manifest.json"
exclude:
  - ".cache"
EOF

if "$MANIFEST" generate --config "$TMP/cfg.yml" >/dev/null 2>&1; then
  ok "generate exits zero"
else
  bad "generate exits zero"
fi

if [[ -s "$TMP/out/manifest.json" ]]; then
  ok "manifest written"
else
  bad "manifest written"
fi

if grep -q '"count": 2' "$TMP/out/manifest.json"; then
  ok "excluded directory skipped"
else
  bad "excluded directory skipped"
fi

if grep -q 'skip.txt' "$TMP/out/manifest.json"; then
  bad "cache file absent from manifest"
else
  ok "cache file absent from manifest"
fi

if "$MANIFEST" verify --root "$TMP/home" --manifest "$TMP/out/manifest.json" >/dev/null 2>&1; then
  ok "verify passes on clean tree"
else
  bad "verify passes on clean tree"
fi

printf 'gamma\n' >> "$TMP/home/notes/a.txt"
if "$MANIFEST" verify --root "$TMP/home" --manifest "$TMP/out/manifest.json" >/dev/null 2>&1; then
  bad "verify catches tampering"
else
  ok "verify catches tampering"
fi

if "$MANIFEST" verify --root "$TMP/home" --manifest "$TMP/missing.json" >/dev/null 2>&1; then
  bad "verify rejects missing manifest"
else
  ok "verify rejects missing manifest"
fi

if "$MANIFEST" generate --root "$TMP/home" --algo md5 >/dev/null 2>&1; then
  bad "unsupported algorithm exits non-zero"
else
  ok "unsupported algorithm exits non-zero"
fi

if [[ $fail -ne 0 ]]; then
  printf '%d checks failed\n' "$fail" >&2
  exit 1
fi
printf 'all checks passed\n'
