# shellcheck shell=bash
# Verification and diff helpers for recorded manifests.

manifest_field() {
  local line=$1 key=$2 rest
  [[ $line == *'"'$key'":"'* ]] || return 1
  rest=${line#*'"'$key'":"'}
  printf '%s' "${rest%%'"'*}"
}

manifest_verify() {
  local manifest=$1
  [[ -r $manifest ]] || manifest_die "manifest not readable: $manifest"
  local tool line path sum actual checked=0 failures=0
  tool=$(manifest_algo_tool)
  while IFS= read -r line || [[ -n $line ]]; do
    path=$(manifest_field "$line" path) || continue
    sum=$(manifest_field "$line" "$MANIFEST_ALGO") || continue
    checked=$((checked + 1))
    if [[ ! -f $MANIFEST_ROOT/$path ]]; then
      printf 'missing\t%s\n' "$path"
      failures=$((failures + 1))
      continue
    fi
    actual=$(manifest_hash_file "$tool" "$MANIFEST_ROOT/$path")
    if [[ $actual != "$sum" ]]; then
      printf 'mismatch\t%s\n' "$path"
      failures=$((failures + 1))
    fi
  done < "$manifest"
  printf 'checked=%d failures=%d\n' "$checked" "$failures" >&2
  [[ $failures -eq 0 ]]
}

manifest_pairs() {
  local manifest=$1 line path sum
  while IFS= read -r line || [[ -n $line ]]; do
    path=$(manifest_field "$line" path) || continue
    sum=$(manifest_field "$line" "$MANIFEST_ALGO") || continue
    printf '%s\t%s\n' "$path" "$sum"
  done < "$manifest"
}

manifest_diff() {
  local left=$1 right=$2 a b
  [[ -r $left ]] || manifest_die "manifest not readable: $left"
  [[ -n $right ]] || manifest_die "diff needs a second manifest via --out"
  [[ -r $right ]] || manifest_die "manifest not readable: $right"
  a=$(mktemp "${TMPDIR:-/tmp}/manifest.a.XXXXXX")
  b=$(mktemp "${TMPDIR:-/tmp}/manifest.b.XXXXXX")
  manifest_pairs "$left" > "$a"
  manifest_pairs "$right" > "$b"
  diff -u "$a" "$b" || true
  rm -f "$a" "$b"
}
