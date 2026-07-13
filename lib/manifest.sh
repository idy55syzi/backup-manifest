# shellcheck shell=bash
# Core manifest logic: config loading, directory walking, JSON emission.

MANIFEST_EXCLUDES=()

manifest_log() {
  printf '[manifest] %s\n' "$*" >&2
}

manifest_die() {
  manifest_log "error: $*"
  exit 2
}

manifest_trim() {
  local s=$1
  s=${s#"${s%%[![:space:]]*}"}
  s=${s%"${s##*[![:space:]]}"}
  printf '%s' "$s"
}

manifest_expand() {
  local v=$1
  v=${v//'${HOME}'/$HOME}
  v=${v//'~'/$HOME}
  printf '%s' "$v"
}

manifest_load_config() {
  local file=$1
  [[ -r $file ]] || manifest_die "config not readable: $file"
  local line key val in_exclude=0
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line%%#*}
    if [[ -z $(manifest_trim "$line") ]]; then
      continue
    fi
    if [[ $line =~ ^[[:space:]]*-[[:space:]]*(.+)$ ]]; then
      if [[ $in_exclude -eq 1 ]]; then
        MANIFEST_EXCLUDES+=("$(manifest_expand "$(manifest_trim "${BASH_REMATCH[1]}")")")
      fi
      continue
    fi
    if [[ $line =~ ^([a-z_]+):[[:space:]]*(.*)$ ]]; then
      key=${BASH_REMATCH[1]}
      val=$(manifest_expand "$(manifest_trim "${BASH_REMATCH[2]}")")
      in_exclude=0
      case $key in
        root) MANIFEST_ROOT=$val ;;
        algorithm) MANIFEST_ALGO=$val ;;
        output) MANIFEST_OUTPUT=$val ;;
        report_dir) MANIFEST_REPORT_DIR=$val ;;
        exclude) in_exclude=1 ;;
        *) manifest_log "ignoring unknown key: $key" ;;
      esac
    fi
  done < "$file"
}

manifest_algo_tool() {
  case $MANIFEST_ALGO in
    sha256)
      if command -v sha256sum >/dev/null 2>&1; then
        printf 'sha256sum'
      elif command -v shasum >/dev/null 2>&1; then
        printf 'shasum -a 256'
      else
        manifest_die "no sha256 tool on PATH"
      fi
      ;;
    sha1)
      if command -v sha1sum >/dev/null 2>&1; then
        printf 'sha1sum'
      elif command -v shasum >/dev/null 2>&1; then
        printf 'shasum -a 1'
      else
        manifest_die "no sha1 tool on PATH"
      fi
      ;;
    *)
      manifest_die "unsupported algorithm: $MANIFEST_ALGO"
      ;;
  esac
}

manifest_is_excluded() {
  local rel=$1 pat
  for pat in "${MANIFEST_EXCLUDES[@]}"; do
    if [[ $rel == "$pat" || $rel == "$pat"/* ]]; then
      return 0
    fi
  done
  return 1
}

manifest_hash_file() {
  local -a cmd
  read -ra cmd <<< "$1"
  "${cmd[@]}" "$2" | awk '{print $1}'
}

manifest_generate() {
  local tool out tmp rel sum size count=0
  local -a entries=()
  tool=$(manifest_algo_tool)
  out=${MANIFEST_OUTPUT:-$MANIFEST_ROOT/.manifest.json}
  mkdir -p "$(dirname -- "$out")"
  tmp=$(mktemp "${TMPDIR:-/tmp}/manifest.XXXXXX")
  while IFS= read -r -d '' file; do
    if [[ $file == "$out" ]]; then
      continue
    fi
    rel=${file#"$MANIFEST_ROOT"/}
    if manifest_is_excluded "$rel"; then
      continue
    fi
    sum=$(manifest_hash_file "$tool" "$file")
    size=$(wc -c < "$file" | tr -d ' ')
    entries+=("{\"path\":\"$rel\",\"size\":$size,\"$MANIFEST_ALGO\":\"$sum\"}")
    count=$((count + 1))
  done < <(find "$MANIFEST_ROOT" -type f -print0 2>/dev/null)

  {
    printf '{\n'
    printf '  "root": "%s",\n' "$MANIFEST_ROOT"
    printf '  "algorithm": "%s",\n' "$MANIFEST_ALGO"
    printf '  "generated": "%s",\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf '  "count": %d,\n' "$count"
    printf '  "entries": [\n'
    local i
    for (( i = 0; i < count; i++ )); do
      printf '    %s' "${entries[$i]}"
      if (( i < count - 1 )); then
        printf ',\n'
      else
        printf '\n'
      fi
    done
    printf '  ]\n}\n'
  } > "$tmp"
  mv "$tmp" "$out"
  manifest_log "wrote $count entries to $out"
  printf '%s\n' "$out"
}
