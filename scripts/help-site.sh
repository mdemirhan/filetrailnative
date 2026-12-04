#!/bin/bash
# File Trail's help site: build it, look at it, publish it.
#   scripts/help-site.sh build     build/site, from site/ and docs/screenshots (bun site/build.ts)
#   scripts/help-site.sh preview   builds, then serves it at http://localhost:8765; a picture not taken yet shows as a
#                                  box naming it (publishing refuses)
#   scripts/help-site.sh publish   builds, then commits it to the gh-pages branch and pushes that branch
# The pages are in site/pages, their screenshots the README's in docs/screenshots and the guide's own in
# build/help-shots (scripts/readme-screenshots.sh, and with --guide, takes them). Only the built site goes to gh-pages,
# so main's history never holds the guide's pictures or the WebP copies. Publishing pushes
# to GitHub: it is run by the owner, or with the owner's yes. GitHub Pages serves the gh-pages branch at
# https://mdemirhan.github.io/filetrailnative/, the address the app's Help menu opens.
set -euo pipefail
cd "$(dirname "$0")/.."

command -v bun >/dev/null || { echo "bun is needed: https://bun.sh" >&2; exit 1; }
command -v cwebp >/dev/null || { echo "cwebp is needed: brew install webp" >&2; exit 1; }

case "${1:-build}" in
    build)
        bun site/build.ts
        ;;
    preview)
        bun site/build.ts --allow-missing
        # A preview still running serves the folder just built: a reload shows it.
        if lsof -nP -iTCP:8765 -sTCP:LISTEN >/dev/null 2>&1; then
            echo "Already served at http://localhost:8765: reload the page to see this build"
            exit 0
        fi
        echo "Serving build/site at http://localhost:8765 (Ctrl-C stops it)"
        cd build/site && exec python3 -m http.server 8765 --bind 127.0.0.1
        ;;
    publish)
        if [ -n "$(git status --porcelain -- site docs/screenshots)" ]; then
            echo "site/ or docs/screenshots has changes not committed: commit them first, so the site published is one main has." >&2
            exit 1
        fi
        bun site/build.ts
        commit="$(git rev-parse --short HEAD)"
        worktree="build/gh-pages"
        rm -rf "$worktree"
        git worktree prune
        if git show-ref --verify --quiet refs/heads/gh-pages || git fetch origin gh-pages:gh-pages 2>/dev/null; then
            git worktree add "$worktree" gh-pages
        else
            git worktree add --detach "$worktree"
            git -C "$worktree" checkout --orphan gh-pages
        fi
        trap 'git worktree remove --force "$worktree" 2>/dev/null || true' EXIT
        find "$worktree" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
        cp -R build/site/. "$worktree/"
        git -C "$worktree" add -A
        if git -C "$worktree" diff --cached --quiet; then
            echo "The published site is already this one."
            exit 0
        fi
        git -C "$worktree" commit -q -m "Help site from $commit"
        git -C "$worktree" push origin gh-pages
        echo "Published. GitHub Pages serves it at https://mdemirhan.github.io/filetrailnative/ in a minute or two."
        ;;
    *)
        echo "Usage: scripts/help-site.sh [build|preview|publish]" >&2
        exit 2
        ;;
esac
