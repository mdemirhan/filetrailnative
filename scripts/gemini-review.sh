#!/bin/bash
# Usage: scripts/gemini-review.sh --brief <file> --out <file> [--base <commit>] [--model <model>]
#
# A read-only review by Gemini, through the Antigravity CLI (`agy`), of this checkout's changes since <base> (where
# the branch left main, by default), committed or not. The brief says what to review and how to report
# (docs/process/reviews.md); the report is written to <out>. Runs in the foreground until Gemini is done, often
# 10 to 30 minutes: an agent runs it in the background.
#
# Why it is run this way, so no one has to find out again:
# - `--mode plan` is what keeps it read-only. In agy's default (auto) mode a headless run approves file writes and
#   commands on its own, whatever `permissions.allow` lists.
# - Plan mode can't run any command headless (each is refused as needing a permission it can't ask for), but reads
#   files freely. So git's view is written to files first: the diff and the status, in a folder given with
#   `--add-dir`; the files themselves Gemini reads in the checkout.
# - No build or test runs: one test run at a time on this Mac (CLAUDE.md), and a review needs neither.
# - The prompt asks it to read the files itself: a headless run ends with Gemini's own answer, so one that handed its
#   reading to subagents wrote only "I have dispatched two searches" as its report (2026-12-05).
set -euo pipefail
cd "$(dirname "$0")/.."

brief=""
out=""
base=""
model="gemini-4-neon-high"
while [ $# -gt 0 ]; do
    case "$1" in
    --brief | --out | --base | --model)
        [ $# -ge 2 ] || { echo "scripts/gemini-review.sh: $1 needs a value" >&2; exit 2; }
        case "$1" in
        --brief) brief="$2" ;;
        --out) out="$2" ;;
        --base) base="$2" ;;
        --model) model="$2" ;;
        esac
        shift
        ;;
    *) echo "scripts/gemini-review.sh: unknown argument $1" >&2; exit 2 ;;
    esac
    shift
done
[ -n "$brief" ] && [ -f "$brief" ] || { echo "scripts/gemini-review.sh: --brief <file> is needed" >&2; exit 2; }
[ -n "$out" ] || { echo "scripts/gemini-review.sh: --out <file> is needed" >&2; exit 2; }
command -v agy >/dev/null || { echo "scripts/gemini-review.sh: agy (the Antigravity CLI) isn't installed" >&2; exit 2; }
[ -n "$base" ] || base="$(git merge-base main HEAD)"

given="$(mktemp -d "${TMPDIR:-/tmp}/gemini-review.XXXXXX")"
trap 'rm -rf "$given"' EXIT
git diff "$base" >"$given/diff.patch"
git status --porcelain >"$given/status.txt"
git log --oneline "$base"..HEAD >"$given/commits.txt"

prompt="You are reviewing code in the git checkout at $PWD, read only.

You can read files but can't run any command, git included. Git's view is in files written for you:
- $given/diff.patch: \`git diff $base\`, every change since $base, committed or not, to tracked files.
- $given/status.txt: \`git status --porcelain\`; the files marked ?? are new and not in the diff: read them in the
  checkout.
- $given/commits.txt: the commits since $base.
Read any other file of the checkout as you need. Change nothing: no file written, nothing planned for approval. Your
answer is the review itself, as the brief below asks.
Read the files yourself, without handing searches to subagents: this run ends with your own answer, and what a
subagent finds after it never reaches the report.

$(cat "$brief")"

agy -p "$prompt" --model "$model" --mode plan --add-dir "$given" --print-timeout 0 >"$out" 2>"$out.log" || true
if [ ! -s "$out" ]; then
    echo "scripts/gemini-review.sh: Gemini wrote no report; its log is $out.log" >&2
    exit 1
fi
echo "Gemini's review: $out"
