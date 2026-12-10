#!/usr/bin/env bash
set -euo pipefail

# NOTE: This is a dev-only script, intended for use by maintainers of this repo.
# It is not a supported installer, and it changes only to suit this repo.
#
# Links all skills in the repository into the local skill directories used by
# each agent harness:
#   - ~/.claude/skills: Claude Code
#   - ~/.agents/skills: Codex and other Agent Skills-compatible harnesses
# Each entry is a symlink into this repo, so a `git pull` is all that's needed
# to keep installed skills up to date.

REPO="$(cd "$(dirname "$0")/.." && pwd -P)"
DESTS=("$HOME/.claude/skills" "$HOME/.agents/skills")

# Collect the repo's skills once, link into every destination. `deprecated/`
# is retired, and `misc/` is kept around but rarely used and not promoted (see
# each bucket's own README): neither belongs in a daily-driver skill
# directory, so both are skipped here, same as everywhere else non-promoted
# skills are kept out. `in-progress/` IS still linked: it's public on purpose,
# feedback wanted, and this local install is exactly where that feedback loop
# runs.
names=()
srcs=()
# `find` runs from inside skills/ so the patterns stay relative: `-path` reads
# its argument as a glob, and the checkout path may hold glob characters.
while IFS= read -r -d '' skill_md; do
  src="$REPO/skills/$(dirname "${skill_md#./}")"
  names+=("$(basename "$src")")
  srcs+=("$src")
done < <(cd "$REPO/skills" && find . -name SKILL.md -not -path '*/node_modules/*' -not -path './deprecated/*' -not -path './misc/*' -print0)

for DEST in "${DESTS[@]}"; do
  # If $DEST is a symlink that resolves into this repo, we'd end up writing the
  # per-skill symlinks back into the repo's own skills/ tree. Detect and bail
  # out instead of polluting the working copy.
  if [ -L "$DEST" ]; then
    resolved="$(readlink -f "$DEST")"
    case "$resolved" in
      "$REPO"|"$REPO"/*)
        echo "error: $DEST is a symlink into this repo ($resolved)." >&2
        echo "Remove it (rm \"$DEST\") and re-run; the script will recreate it as a real dir." >&2
        exit 1
        ;;
    esac
  fi

  mkdir -p "$DEST"

  # Remove stale links to skills that have since been renamed, removed, or
  # moved to `misc/` or `deprecated/`. A link counts as stale only when it
  # points at a skill folder of this repo (skills/<bucket>/<name>, however the
  # repo path was spelt when the link was made) and that folder no longer
  # holds a SKILL.md or sits in `misc/` or `deprecated/`. Links to a live skill
  # under another name, links into a skill's sub-folders, and links elsewhere
  # are left alone.
  for link in "$DEST"/*; do
    [ -L "$link" ] || continue
    t="$(readlink "$link")"
    case "$t" in /*) ;; *) t="$DEST/$t" ;; esac
    bucket_dir="$(cd "$(dirname "$t")" 2>/dev/null && pwd -P)" || continue
    [ "$(dirname "$bucket_dir")" = "$REPO/skills" ] || continue
    skill_dir="$bucket_dir/$(basename "$t")"
    case "$(basename "$bucket_dir")" in
      misc|deprecated) ;;
      *) [ -f "$skill_dir/SKILL.md" ] && continue ;;
    esac
    rm "$link"
    echo "removed stale $(basename "$link") ($DEST)"
  done

  for i in "${!names[@]}"; do
    name="${names[$i]}"
    src="${srcs[$i]}"
    target="$DEST/$name"

    if [ -e "$target" ] && [ ! -L "$target" ]; then
      rm -rf "$target"
    fi

    ln -sfn "$src" "$target"
    echo "linked $name -> $src ($DEST)"
  done
done
