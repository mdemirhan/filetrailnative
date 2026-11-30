#!/bin/bash
# Usage: scripts/lint.sh [--fix] [--base <commit>] [--all]
#
# The format lint of scripts/ci.sh on its own, in seconds: the Swift files changed since <base> (main by default),
# committed or not, and the files not yet added. --fix formats them in place first. --all lints everything, as a full
# run does. No test lock: it only reads (or, with --fix, rewrites) the sources.
set -euo pipefail
cd "$(dirname "$0")/.."

fix=0
all=0
base=main
while [ $# -gt 0 ]; do
    case "$1" in
    --fix) fix=1 ;;
    --all) all=1 ;;
    --base)
        [ $# -ge 2 ] || { echo "scripts/lint.sh: --base needs a commit" >&2; exit 2; }
        base="$2"
        shift
        ;;
    *)
        echo "usage: scripts/lint.sh [--fix] [--base <commit>] [--all]" >&2
        exit 2
        ;;
    esac
    shift
done

if [ "$all" = 1 ]; then
    files=()
    while IFS= read -r file; do files+=("$file"); done < <(find Sources Tests tools Package.swift -name '*.swift' | sort)
else
    merge_base=$(git merge-base "$base" HEAD)
    files=()
    while IFS= read -r file; do
        [ -f "$file" ] && files+=("$file")
    done < <(
        {
            git diff --name-only "$merge_base" -- '*.swift'
            git ls-files --others --exclude-standard -- '*.swift'
        } | sort -u
    )
fi

if [ ${#files[@]} -eq 0 ]; then
    echo "lint: no changed Swift files"
    exit 0
fi
if [ "$fix" = 1 ]; then
    xcrun swift-format format -i "${files[@]}"
fi
if xcrun swift-format lint --strict "${files[@]}"; then
    echo "lint: ${#files[@]} files clean"
else
    echo "lint: issues above (scripts/lint.sh --fix formats what it can)" >&2
    exit 1
fi
