#!/bin/bash
# scripts/release.sh <major|minor|patch|X.Y.Z> [--yes] [--dry-run]   the release's run
# scripts/release.sh notes X.Y.Z                                     its notes, from main on GitHub, onto its release
# scripts/release.sh publish X.Y.Z [--yes]                           its draft published, once its notes are on it
#
# The run, from a clean checkout of the commit that is main on GitHub, checks the commit (scripts/ci.sh --full with the large-file tests, the
# release-only tests and the fuzz tests at more cases from a seed of the day, then the tests of real windows), tags it
# vX.Y.Z (the version comes from the tag, see scripts/version.sh), builds the signed and notarized app, pushes the tag,
# and makes a draft GitHub release with the disk image and the ZIP. Nothing is published by this script: publish the
# draft on GitHub. The frame times of scrolling aren't part of a release: scripts/frame-times.sh measures them on demand.
#
# The notes are docs/releases/X.Y.Z.md, written for people and committed to main: the GitHub release's text and the
# guide's What's New page are both made from that one file (docs/decisions/code.md, "Each release's notes are a file on
# main"). They aren't needed to start: the run takes minutes, and the notes are written and read over meanwhile. The run
# gives the draft the notes when the commit it checks has them already, and a line saying they are coming otherwise;
# "notes" puts them on the release once they are on main on GitHub, and puts them on again after a correction to the
# file. "publish" publishes the draft only when its text is the file's, word for word. The tag's message is the release's
# name alone: the notes are a file, and a tag pushed to GitHub can't be corrected.
#
# The run needs no branch: a checkout of main's commit made for the release (git worktree add --detach <folder>
# origin/main) leaves main free to take the notes while it runs.
#
# The first release is asked for by exact version: there is no release yet for major, minor or patch to count from.
#
# --dry-run stops after saying what it would release. --yes skips the question before the release starts.
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"
# shellcheck source=lib/release-lib.sh
source scripts/lib/release-lib.sh
# shellcheck source=lib/test-lock.sh
source scripts/lib/test-lock.sh

OUT_DIR="build/release"
APP_BUNDLE="${OUT_DIR}/File Trail.app"
SHARE_FILES=("${OUT_DIR}/FileTrail-arm64.dmg" "${OUT_DIR}/FileTrail-arm64.zip")
USAGE="Usage: scripts/release.sh <major|minor|patch|X.Y.Z> [--yes] [--dry-run]
       scripts/release.sh notes X.Y.Z
       scripts/release.sh publish X.Y.Z [--yes]"
# The draft's text until its notes are put on it; "publish" refuses it.
NOTES_TO_COME="The notes for this release are being written."

die() {
    echo "$1" >&2
    exit 1
}

# Runs a step with its output on screen; stops the release when it fails.
run() {
    local title="$1"
    shift
    printf '\n==> %s\n' "${title}"
    "$@" || die "${title} failed."
}

# Stops the release when the checkout changed while it ran (a commit, or an edit made in the meantime), so the tag, the
# build and what was checked are the same code.
assert_unchanged_since() {
    if [[ "$(git rev-parse HEAD)" != "$1" ]]; then
        die "HEAD moved during $2: run the release again."
    fi
    if [[ -n "$(git status --porcelain)" ]]; then
        die "Files changed during $2: commit or set them aside, then run again."
    fi
}

ACTION=run
REQUEST=""
YES=0
DRY_RUN=0
if [[ "${1:-}" == notes || "${1:-}" == publish ]]; then
    ACTION="$1"
    shift
fi
while [[ $# -gt 0 ]]; do
    case "$1" in
        --yes) YES=1 ;;
        --dry-run) [[ "${ACTION}" == run ]] || die "${USAGE}"; DRY_RUN=1 ;;
        --*) die "${USAGE}" ;;
        *) [[ -z "${REQUEST}" ]] || die "${USAGE}"; REQUEST="$1" ;;
    esac
    shift
done
[[ -n "${REQUEST}" ]] || die "${USAGE}"

# notes and publish: the release's notes as main on GitHub has them, and what its release on GitHub shows.
if [[ "${ACTION}" != run ]]; then
    [[ "${REQUEST}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "${USAGE}"
    TAG="v${REQUEST}"
    NOTES_FILE="docs/releases/${REQUEST}.md"
    command -v gh >/dev/null || die "gh isn't installed: the release is on GitHub."
    gh auth status >/dev/null 2>&1 || die "gh isn't signed in to GitHub: run gh auth login first."
    run "Fetching main from GitHub" git fetch --quiet origin
    NOTES_DIR="$(mktemp -d -t filetrail-release)"
    trap 'rm -rf "${NOTES_DIR}"' EXIT
    git show "origin/main:${NOTES_FILE}" >"${NOTES_DIR}/notes.md" 2>/dev/null ||
        die "${NOTES_FILE} isn't on main on GitHub: commit it, land it on main and push main first."
    grep -q '[^[:space:]]' "${NOTES_DIR}/notes.md" || die "${NOTES_FILE} on main is empty."
    STATE="$(gh release view "${TAG}" --json isDraft --jq .isDraft 2>&1)" ||
        die "There is no release ${TAG} on GitHub: scripts/release.sh makes it. (${STATE})"
    if [[ "${ACTION}" == notes ]]; then
        run "Putting ${NOTES_FILE} on the ${TAG} release" gh release edit "${TAG}" --notes-file "${NOTES_DIR}/notes.md"
        if [[ "${STATE}" == true ]]; then
            printf '\nThe draft %s has its notes. Publish it with: scripts/release.sh publish %s\n' "${TAG}" "${REQUEST}"
        else
            printf '\n%s\n' "The release ${TAG} has the corrected notes. Publish the guide again for What's New: scripts/help-site.sh publish"
        fi
        exit 0
    fi
    [[ "${STATE}" == true ]] || die "${TAG} is published already."
    # GitHub may keep the text with Windows line ends, and with or without the last line's end.
    normalized() { tr -d '\r' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'; }
    gh release view "${TAG}" --json body --jq .body | normalized >"${NOTES_DIR}/draft.md" ||
        die "gh couldn't read the draft ${TAG}'s text."
    if ! normalized <"${NOTES_DIR}/notes.md" | cmp -s - "${NOTES_DIR}/draft.md"; then
        die "The draft ${TAG}'s text isn't ${NOTES_FILE} as main on GitHub has it: put the notes on first (scripts/release.sh notes ${REQUEST})."
    fi
    if [[ "${YES}" == 0 ]]; then
        ANSWER=""
        read -r -p "Publish ${TAG}? [y/N] " ANSWER || true
        if [[ ! "${ANSWER}" =~ ^[[:space:]]*[yY][[:space:]]*$ ]]; then
            echo "Nothing was done."
            exit 0
        fi
    fi
    run "Publishing ${TAG}" gh release edit "${TAG}" --draft=false
    URL="$(gh release view "${TAG}" --json url --jq .url || true)"
    printf '\n%s\n' "${TAG} is out: ${URL:-see the releases page on GitHub}" \
        "Publish the guide for What's New: scripts/help-site.sh publish"
    exit 0
fi

# What stands in the way of releasing this commit, one a line; nothing when it can be released.
PROBLEMS=""
add_problem() {
    PROBLEMS+="$1"$'\n'
}

if [[ -n "$(git status --porcelain)" ]]; then
    add_problem "There are uncommitted changes: commit or set them aside first."
fi
run "Fetching main and the tags from GitHub" git fetch --quiet --tags origin
if [[ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]]; then
    add_problem "This commit isn't main on GitHub: push main (git push origin main), or check out main's commit (git worktree add --detach <folder> origin/main), so the release is a commit GitHub has."
fi
# Without gh the release would stop only after the tag is on GitHub.
GH_READY=0
if ! command -v gh >/dev/null; then
    add_problem "gh isn't installed: the draft release is made with it."
elif ! gh auth status >/dev/null 2>&1; then
    add_problem "gh isn't signed in to GitHub: run gh auth login first."
else
    GH_READY=1
fi

# The tests that read the fixture trees are skipped without them, which a release mustn't do quietly.
FIXTURES="${FILETRAIL_DEV_CACHE:-${HOME}/Library/Caches/filetrail-dev}/fixtures"
for tree in names lighthouse large diskimages; do
    if [[ ! -f "${FIXTURES}/${tree}/.fixture-version" ]]; then
        add_problem "The test fixtures aren't built (${FIXTURES}/${tree} is missing): run bun tools/fixtures/generate.ts first."
        break
    fi
done

# The disk image tests are part of what a release checks.
if [[ -n "${FILETRAIL_NO_DISK_IMAGES:-}" ]]; then
    add_problem "FILETRAIL_NO_DISK_IMAGES is set, which skips the tests on disk images: unset it first."
fi

# What is checked, tagged and built: the commit found clean and on GitHub here.
CHECKED_COMMIT="$(git rev-parse HEAD)"
TAGS="$(git tag --list | release_tags)"
LATEST="$(latest_release <<<"${TAGS}")"

# The release tags on GitHub, whether or not they were fetched here.
REMOTE_TAGS="$(git ls-remote --tags --refs origin | sed 's|.*refs/tags/||' | release_tags)" ||
    die "git couldn't read the tags on GitHub."
LATEST_ON_GITHUB="$(latest_release <<<"${REMOTE_TAGS}")"
LATEST_TAG=""
LATEST_STATE=""
# Without gh, whether the last release is out can't be asked: the problem above says why.
if [[ -n "${LATEST_ON_GITHUB}" && "${GH_READY}" == 1 ]]; then
    LATEST_TAG="v${LATEST_ON_GITHUB}"
    if ANSWER="$(gh release view "${LATEST_TAG}" --json isDraft --jq .isDraft 2>&1)"; then
        if [[ "${ANSWER}" == true ]]; then LATEST_STATE=draft; else LATEST_STATE=published; fi
    elif grep -iq "release not found" <<<"${ANSWER}"; then
        LATEST_STATE=missing
    else
        die "gh couldn't tell whether ${LATEST_TAG} is released: ${ANSWER}"
    fi
fi
# A release that didn't finish would be skipped over by the next version: each one is finished, or undone, before another
# is made.
UNFINISHED="$(find_unfinished_releases "${TAGS}" "${REMOTE_TAGS}" "${LATEST_TAG}" "${LATEST_STATE}")"
if [[ -n "${UNFINISHED}" ]]; then
    add_problem "${UNFINISHED}"
fi

if [[ -z "${LATEST}" && "${REQUEST}" =~ ^(major|minor|patch)$ ]]; then
    die "There is no release yet for ${REQUEST} to count from: ask for the first one by exact version, like 0.1.0.
${USAGE}"
fi
VERSION="$(next_version "${LATEST}" "${REQUEST}" 2>&1)" || die "${VERSION}
${USAGE}"
TAG="v${VERSION}"
if [[ -n "$(git tag --list "${TAG}")" ]]; then
    add_problem "${TAG} already exists."
fi
RELEASED_HERE="$(git tag --points-at HEAD | release_tags | paste -s -d , - | sed 's/,/, /g')"
if [[ -n "${RELEASED_HERE}" ]]; then
    add_problem "This commit is already released as ${RELEASED_HERE}."
fi
if [[ -n "${PROBLEMS}" && "${DRY_RUN}" == 0 ]]; then
    die "${PROBLEMS%$'\n'}"
fi

if [[ -n "${LATEST}" ]]; then
    SUBJECTS="$(git log --no-merges --format=%s "v${LATEST}..HEAD")"
    AFTER=" (after ${LATEST})"
else
    SUBJECTS="$(git log --no-merges --format=%s HEAD)"
    AFTER=""
fi
COMMIT_COUNT="$(grep -c . <<<"${SUBJECTS}" || true)"
printf '\nFile Trail %s%s, from %s, %s commits.\n' "${VERSION}" "${AFTER}" "$(git log -1 --format='%h %s')" "${COMMIT_COUNT}"
NOTES_FILE="docs/releases/${VERSION}.md"
if [[ -f "${NOTES_FILE}" ]] && grep -q '[^[:space:]]' "${NOTES_FILE}"; then
    printf 'The notes: %s, in this commit.\n' "${NOTES_FILE}"
else
    NOTES_FILE=""
    printf 'The notes: docs/releases/%s.md, not in this commit; they go on the draft afterwards.\n' "${VERSION}"
fi

if [[ "${DRY_RUN}" == 1 ]]; then
    while IFS= read -r problem; do
        [[ -z "${problem}" ]] || echo "Would stop: ${problem}"
    done <<<"${PROBLEMS}"
    printf '\nDry run: the tags were fetched; nothing was checked, tagged, built or pushed.\n'
    exit 0
fi
if [[ "${YES}" == 0 ]]; then
    ANSWER=""
    read -r -p "Check, tag, build and draft ${TAG}? [y/N] " ANSWER || true
    if [[ ! "${ANSWER}" =~ ^[[:space:]]*[yY][[:space:]]*$ ]]; then
        echo "Nothing was done."
        exit 0
    fi
fi

# The fuzz tests draw many more cases than a commit's check, from a seed of the day: a failure names the seed that makes
# it again.
FUZZ_SEED="$(date +%Y%m%d)"
printf '\nThe fuzz tests start at seed %s (UNDO_FUZZ_SEED, BATCH_RENAME_FUZZ_SEED).\n' "${FUZZ_SEED}"
run "Clean build with zero warnings, every test including the large-file and release-only ones, format lint, and the release app" \
    env FILETRAIL_LARGE_FILE_TESTS=1 FILETRAIL_RELEASE_TESTS=1 UNDO_FUZZ_CASES=1000 UNDO_FUZZ_SEED="${FUZZ_SEED}" \
    BATCH_RENAME_FUZZ_CASES=4000 BATCH_RENAME_FUZZ_SEED="${FUZZ_SEED}" scripts/ci.sh --full

# The tests that put windows, menus and a disk on screen: the only tests of real windows, so a release runs them.
GUI_LOG="build/logs/release-gui-tests.log"
mkdir -p build/logs
printf '\n==> %s\n' "The tests that drive real windows"
# Behind the lock scripts/ci.sh takes, so no other test run on this Mac goes on beside them.
with_test_lock "the release's tests of real windows" \
    env FILETRAIL_GUI_TESTS=1 swift test --filter GUITests 2>&1 |
    tee "${GUI_LOG}" || die "The tests that drive real windows failed."
ran_some_tests "${GUI_LOG}" || die "The tests that drive real windows ran no test: --filter GUITests matched none."

# The checks take minutes: what is tagged must still be what was checked.
assert_unchanged_since "${CHECKED_COMMIT}" "the checks"

TAGGED=0
PUSHED=0
DRAFTED=0
NOTES_DIR=""
finish() {
    local status=$?
    [[ -z "${NOTES_DIR}" ]] || rm -rf "${NOTES_DIR}"
    if [[ "${status}" != 0 && "${PUSHED}" == 0 ]]; then
        # Not on GitHub yet: the tag goes, so the release can simply be tried again.
        if [[ "${TAGGED}" == 1 ]]; then
            git tag -d "${TAG}" >/dev/null 2>&1 || true
            printf '\n%s was taken back; nothing reached GitHub.\n' "${TAG}" >&2
        fi
    elif [[ "${status}" != 0 && "${TAGGED}" == 1 ]]; then
        if [[ "${DRAFTED}" == 0 ]]; then
            printf '\n%s is on GitHub. Finish the release there, or delete the tag (git push origin :%s; git tag -d %s) to start over.\n' \
                "${TAG}" "${TAG}" "${TAG}" >&2
        fi
    fi
    exit "${status}"
}
trap finish EXIT
# Ctrl-C and the like go through finish too, or a stopped release would leave its tag.
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# The tag's message is the release's name; the draft's text is the notes this commit has, or a line saying they are
# coming.
NOTES_DIR="$(mktemp -d -t filetrail-release)"
if [[ -n "${NOTES_FILE}" ]]; then
    cp "${NOTES_FILE}" "${NOTES_DIR}/notes.md" || die "${NOTES_FILE} couldn't be read."
else
    echo "${NOTES_TO_COME}" >"${NOTES_DIR}/notes.md"
fi
run "Tagging ${TAG}" git tag -a -m "File Trail ${VERSION}" "${TAG}" "${CHECKED_COMMIT}"
TAGGED=1

run "Building, signing and notarizing the app" scripts/make-release-app.sh --notarize
PLIST="${APP_BUNDLE}/Contents/Info.plist"
BUILT="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "${PLIST}")"
RECORDED="$(/usr/libexec/PlistBuddy -c "Print :FTVersion" "${PLIST}")"
if [[ "${BUILT}" != "${VERSION}" || "${RECORDED}" != "${VERSION}" ]]; then
    die "The app was built as ${RECORDED} (bundle ${BUILT}), not ${VERSION}."
fi
for file in "${SHARE_FILES[@]}"; do
    [[ -f "${file}" ]] || die "The build left no ${file}."
done

# The app was built from the working tree: it must still be the tagged commit.
assert_unchanged_since "${CHECKED_COMMIT}" "the build"
# Main is on GitHub already: the release's commit is the one checked there.
run "Pushing ${TAG} to GitHub" git push origin "${TAG}"
PUSHED=1

run "Making a draft release on GitHub" gh release create "${TAG}" --draft --verify-tag --title "${TAG}" \
    --notes-file "${NOTES_DIR}/notes.md" "${SHARE_FILES[@]}"
DRAFTED=1

URL="$(gh release view "${TAG}" --json url --jq .url || true)"
printf '\nDraft release %s is ready: %s\n' "${TAG}" "${URL:-see the releases page on GitHub}"
if [[ -n "${NOTES_FILE}" ]]; then
    printf 'It has its notes. Publish it with: scripts/release.sh publish %s\n' "${VERSION}"
else
    printf 'Its notes come next: commit docs/releases/%s.md, land it on main and push main, then run\nscripts/release.sh notes %s and scripts/release.sh publish %s.\n' "${VERSION}" "${VERSION}" "${VERSION}"
fi
