#!/bin/bash
# Vercel "Ignored Build Step" (vercel.json "ignoreCommand"). Vercel's convention is
# inverted: exit 0 SKIPS the build, exit 1 builds.
#
# Why: every push builds the site, and a push that only touches README, TODO, AGENTS, CLAUDE, devpost/ and hackathons/ notes
# changes nothing the site serves. Those builds cost Build CPU on the team's Vercel plan
# (Matt, 2026-12-03: skip builds that change nothing the site uses).
#
# The comparison is against VERCEL_GIT_PREVIOUS_SHA, the last SUCCESSFUL deployment of
# this project and branch, not against HEAD^. One push can carry several commits, and a
# code commit followed by a docs commit must still build. A skipped deploy is Canceled,
# not successful, so the next push is compared with the last deploy that really built.
#
# Skip only when EVERY changed path is on the non-site list below. Every doubtful case
# builds: no previous SHA, the SHA is not in the clone and cannot be fetched, the diff
# fails, the diff is empty (an empty commit pushed on purpose to redeploy), or a path
# that is not listed. To exclude more, add a pattern to is_non_site(), and never add a
# path the build reads (content, data, src, public, scripts the build runs, markdown the
# site renders). The script needs only git, so it can be tried on any two commits:
#   VERCEL_GIT_PREVIOUS_SHA=<older> VERCEL_GIT_COMMIT_SHA=<newer> bash scripts/vercel-ignore.sh; echo $?

build() {
  echo "vercel-ignore: $1, building"
  exit 1
}

is_non_site() {
  case "$1" in
    # next build type-checks every .ts/.tsx file the tsconfig includes, wherever it sits.
    *.ts|*.tsx|*.mts|*.cts) return 1 ;;
    # Non-site: notes, plans, research and tools the build never reads.
    README.md|AGENTS.md|CLAUDE.md|TODO.md|LICENSE|devpost/*|hackathons/*) return 0 ;;
    *) return 1 ;;
  esac
}

prev="${VERCEL_GIT_PREVIOUS_SHA:-}"
head="${VERCEL_GIT_COMMIT_SHA:-$(git rev-parse HEAD 2>/dev/null)}"

[ -n "$prev" ] || build "no previous deploy SHA (first deploy of this branch)"
[ -n "$head" ] || build "cannot tell which commit is being built"
[ "$prev" != "$head" ] || build "redeploy of the deployed commit"

# Vercel clones shallowly (depth 10). If the last deploy is out of reach, fetch just that
# commit; if that fails too, build.
if ! git cat-file -e "${prev}^{commit}" 2>/dev/null; then
  git fetch --quiet --no-tags --depth=1 origin "$prev" 2>/dev/null
  git cat-file -e "${prev}^{commit}" 2>/dev/null || build "last deploy ${prev:0:7} is not in the clone and could not be fetched"
fi
git cat-file -e "${head}^{commit}" 2>/dev/null || build "commit ${head:0:7} is not in the clone"

# --no-renames lists both ends of a move, so a file moved out of a docs folder counts.
changed="$(git -c core.quotepath=false diff --name-only --no-renames "$prev" "$head" 2>/dev/null)" || build "git diff failed"
[ -n "$changed" ] || build "no file changes since ${prev:0:7}"

while IFS= read -r file; do
  is_non_site "$file" || build "site file changed since ${prev:0:7}: $file"
done <<< "$changed"

echo "vercel-ignore: only non-site files changed since ${prev:0:7}, skipping (the deploy shows as Canceled)"
exit 0
