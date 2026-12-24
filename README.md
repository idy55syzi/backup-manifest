# backup-manifest

Checksum manifests for a home directory, so a restore can be checked before it
is trusted. Generate one index, verify it later, diff two runs when a backup
looks suspicious.

## What it does

- walks a root directory and records path, size, and hash for every regular file
- skips paths listed under `exclude` in the yaml config
- writes a single JSON index that survives round trips through `diff`
- `verify` rehashes the tree and reports `missing` or `mismatch` per path
- `diff` prints a unified diff of `path<TAB>hash` pairs from two indexes

Edge cases worth knowing:

- the index file itself is skipped when it lives inside the scanned root
- symlinks are not followed; only regular files are hashed
- `sha256sum` is preferred, `shasum -a 256` is the fallback
- `verify` compares against the root given on the command line, not the one
  stored in the index, so a mounted snapshot can be checked in place
- exit 2 means bad arguments or an unreadable config, exit 1 means verify failed

## Usage

```sh
bin/manifest generate --config config/manifest.yml
bin/manifest verify --root "$HOME" --manifest "$HOME/.cache/manifest/index.json"
bin/manifest diff --manifest old.json --out new.json
```

Config keys are `root`, `algorithm`, `output`, `report_dir`, and the `exclude`
list. Values expand `${HOME}` and `~`.

## Tests

```sh
tests/run.sh
```

The suite builds a throwaway home in `$TMPDIR`, generates an index, verifies a
clean tree, then tampers with a file to confirm the mismatch path fires.

## Layout

- `bin/manifest` — argument parsing and dispatch
- `lib/manifest.sh` — config, walking, hashing, JSON emission
- `lib/verify.sh` — verify and diff helpers
- `config/manifest.yml` — example defaults
- `tests/run.sh` — shell test harness
