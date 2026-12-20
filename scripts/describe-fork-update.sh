#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fork="$root/invidious"
max_commits=100
if (( $# != 2 )) || [[ ! "$1" =~ ^[0-9a-f]{40,64}$ || ! "$2" =~ ^[0-9a-f]{40,64}$ ]]; then
  echo "Usage: $0 <old-fork-commit> <new-fork-commit>" >&2
  exit 1
fi
before="$1"
after="$2"

# Upstream text stays inside code blocks so it cannot mention users or
# reference issues from the pull request.
fenced() {
  local content fence='```'
  content="$(cat)"
  while [[ "$content" == *"$fence"* ]]; do
    fence+='`'
  done
  printf '%s\n%s\n%s\n' "$fence" "$content" "$fence"
}

has_commit() {
  git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null
}

compare_link() {
  local url="${1%.git}"
  if [[ "$url" == https://* ]]; then
    printf ' ([compare](%s/compare/%s...%s))' "$url" "$2" "$3"
  fi
}

commits() {
  local repo="$1" old="$2" new="$3" total
  if ! has_commit "$repo" "$old" || ! has_commit "$repo" "$new"; then
    echo "The commit list is unavailable because a revision is missing from the clone."
    return
  fi
  total="$(git -C "$repo" rev-list --count "$old..$new")"
  if (( total == 0 )); then
    echo "No new commits: the new revision is not ahead of the old one."
    return
  fi
  git -C "$repo" log --max-count="$max_commits" --date=short --format='%h %ad %s' "$old..$new" | fenced
  if (( total > max_commits )); then
    echo
    echo "Showing the newest $max_commits of $total commits."
  fi
}

fork_url="$(git config -f "$root/.gitmodules" submodule.invidious.url || true)"
printf 'Fork revision: `%s` → `%s`%s\n\n' "$before" "$after" "$(compare_link "$fork_url" "$before" "$after")"
echo "### Fork commits"
echo
commits "$fork" "$before" "$after"

if has_commit "$fork" "$before" && has_commit "$fork" "$after"; then
  echo
  echo "### Changed files in the fork"
  echo
  git -C "$fork" diff --stat=100 --stat-count=100 "$before" "$after" | fenced

  while read -r old_mode new_mode old new _ path; do
    [[ "$old_mode" == :160000 && "$new_mode" == 160000 ]] || continue
    url="$(git -C "$fork" config -f .gitmodules "submodule.$path.url" || true)"
    echo
    printf '### Submodule `%s`\n\n' "$path"
    printf '`%s` → `%s`%s\n' "$old" "$new" "$(compare_link "$url" "$old" "$new")"
    if [[ -e "$fork/$path/.git" ]]; then
      echo
      commits "$fork/$path" "$old" "$new"
    fi
  done < <(git -C "$fork" diff --raw --no-abbrev "$before" "$after")
fi
