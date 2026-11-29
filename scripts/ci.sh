#!/bin/bash
# Quiet CI: one line per step, failures extracted from the log. Full logs are in build/logs/<step>.log.
# Usage: scripts/ci.sh [--scope <test filter> | --affected] [--full] [--no-lock]
# --full is the check before a release: it builds from clean, and builds the release app as well.
# --no-lock runs at once, beside any other test run on this Mac: only for an exception (a run that holds the lock and
# can't be stopped), as runs side by side stall each other and fail.
set -uo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=lib/test-runs.sh
source scripts/lib/test-runs.sh
# shellcheck source=lib/path-readbacks.sh
source scripts/lib/path-readbacks.sh
# shellcheck source=lib/test-lock.sh
source scripts/lib/test-lock.sh

# One run at a time on this Mac, from any checkout or worktree (scripts/lib/test-lock.sh): the run starts again holding
# the lock, once it is free.
if ! lock="$(test_lock_path)"; then
    echo "scripts/ci.sh: $PWD isn't a git checkout, so it can't wait its turn for the other runs" >&2
    exit 2
fi
no_lock=0
for arg in "$@"; do [ "$arg" = --no-lock ] && no_lock=1; done
if [ "$no_lock" = 1 ]; then
    echo "scripts/ci.sh: --no-lock: running beside whatever else tests on this Mac; a failure may be the other run's doing" >&2
elif ! test_lock_held "$lock"; then
    with_test_lock "scripts/ci.sh $*" "$PWD/scripts/ci.sh" "$@"
    exit $?
fi

scope=""
affected=0
full=0
while [ $# -gt 0 ]; do
    case "$1" in
    --scope)
        if [ $# -lt 2 ] || [ -z "$2" ]; then
            echo "scripts/ci.sh: --scope needs a test filter" >&2
            exit 2
        fi
        scope="$2"
        shift 2
        ;;
    --affected)
        affected=1
        shift
        ;;
    --full)
        full=1
        shift
        ;;
    --no-lock)
        shift
        ;;
    *)
        echo "usage: scripts/ci.sh [--scope <filter> | --affected] [--full] [--no-lock]" >&2
        exit 2
        ;;
    esac
done
if [ -n "$scope" ] && [ "$affected" = 1 ]; then
    echo "scripts/ci.sh: --scope and --affected don't go together" >&2
    exit 2
fi

logs=build/logs
mkdir -p "$logs"
out="$logs/ci-summary.txt"
: >"$out"
# A run beside others says so where its results are read.
[ "$no_lock" = 1 ] && echo "note: run with --no-lock, beside any other test run on this Mac" >>"$out"
# What is newer than this came during the run (the crash reports listed after a failure).
started="$logs/.ci-started"
touch "$started"
failed=0

# In a terminal, each test is shown as it starts and ends, with how long it took; a run with no terminal stays quiet. Ctrl-C
# stops the whole run.
if [ -t 1 ]; then
    CI_LIVE=1
    exec 9>&1
else
    CI_LIVE=0
fi
export CI_LIVE
trap 'echo "stopped" >&2; exit 130' INT

test_lines() {
    awk '{ gsub(/\033\[[0-9;]*m/, "") }
        after_issue { after_issue = 0; if (/^↳/) { print; fflush(); next } }
        /^(◇|✔|✘|➜) Test / && !/Test run started/ { print; fflush(); after_issue = /recorded an issue/ }'
}

# follow_tests <log>: shows the tests of a log while it is written. The log itself is left to the process writing it.
follow_tests() {
    [ "$CI_LIVE" = 1 ] || return 0
    : >>"$1"
    tail -n +1 -f "$1" > >(test_lines >&9) &
    followers+=($!)
    # No "Terminated" line when it is stopped.
    disown $!
}

stop_following() {
    [ "$CI_LIVE" = 1 ] || return 0
    # tail's last look, and then the lines on their way.
    sleep 1
    [ -n "${followers[*]-}" ] && kill "${followers[@]}" 2>/dev/null
    followers=()
    sleep 0.2
}
followers=()

# step <name> <extract pattern> <command...>; a "warning:" in the log fails the step when WARN_FAILS=1.
step() {
    local name="$1" pattern="$2" log="$logs/$1.log"
    shift 2
    local start=$SECONDS status=0
    "$@" >"$log" 2>&1 || status=$?
    if [ "$status" -eq 0 ] && [ "${WARN_FAILS:-0}" = 1 ] && grep -q 'warning:' "$log"; then
        status=1
    fi
    local elapsed=$((SECONDS - start))
    if [ "$status" -eq 0 ]; then
        echo "PASS $name (${elapsed}s)" >>"$out"
    else
        failed=1
        echo "FAIL $name (${elapsed}s)" >>"$out"
        # Strip ANSI colors, then keep the relevant lines.
        sed $'s/\x1b\\[[0-9;]*m//g' "$log" | grep -E "$pattern" | awk '!seen[$0]++' | cut -c1-300 | head -60 >>"$out"
    fi
}

# The files the last commit changed, and those changed since and not committed yet, new files included: what a check
# before or right after a commit is about. A file moved counts at both its places: the bundle it left must run too.
changed_files() {
    {
        git diff --name-only --no-renames HEAD~1
        git ls-files --others --exclude-standard
    } 2>/dev/null | sort -u
}

# The test bundles that can see the files on stdin, one line of names: "all", or "none". A bundle links only the targets
# below it (FTFoundation, FTFileSystem, FTOperations, FTAppKit), so a change reaches its target's bundle and those above.
# What isn't known to reach only some bundles reaches them all: the Golden files and scripts/ are read by the tests.
affected_bundles() {
    local all=0 foundation=0 fileSystem=0 operations=0 appKit=0 file names=""
    while IFS= read -r file; do
        case "$file" in
        Sources/FTOperations/*) operations=1 appKit=1 ;;
        Sources/FTFileSystem/*) fileSystem=1 operations=1 appKit=1 ;;
        Sources/FTAppKit/* | Sources/FileTrail/*) appKit=1 ;;
        Tests/FTFoundationTests/*) foundation=1 ;;
        Tests/FTFileSystemTests/*) fileSystem=1 ;;
        Tests/FTOperationsTests/*) operations=1 ;;
        Tests/FTAppKitTests/*) appKit=1 ;;
        Sources/* | Tests/*) all=1 ;;
        docs/* | *.md) ;;
        *) all=1 ;;
        esac
    done
    if [ "$all" = 1 ]; then
        echo all
        return
    fi
    [ "$foundation" = 1 ] && names="$names FTFoundationTests"
    [ "$fileSystem" = 1 ] && names="$names FTFileSystemTests"
    [ "$operations" = 1 ] && names="$names FTOperationsTests"
    [ "$appKit" = 1 ] && names="$names FTAppKitTests"
    echo "${names:- none}" | cut -c2-
}

# Empty runs every bundle.
bundles=""
if [ "$affected" = 1 ]; then
    changed="$(changed_files)"
    if ! git rev-parse --verify -q 'HEAD~1^{commit}' >/dev/null; then
        # No commit before this one to compare with: what changed can't be told, so all of it runs, the format lint
        # included.
        bundles=all
        affected=0
        echo "affected: all (no previous commit to compare with)" >>"$out"
    elif [ -z "$changed" ]; then
        # Nothing to go by (an empty commit, nothing changed since): a run that checked nothing would pass, so all of
        # it runs, the format lint included.
        bundles=all
        affected=0
        echo "affected: all (no file changed since the previous commit)" >>"$out"
    else
        bundles="$(echo "$changed" | affected_bundles)"
        echo "affected: $bundles" >>"$out"
    fi
    [ "$bundles" = all ] && bundles=""
fi

# The app and the tests in one build, which fails on a warning. A build reports the warnings only of the files it
# compiles, so one that reuses earlier work can pass with a warning in a file it didn't compile again: --full (the
# release's check) starts from clean.
if [ "$full" = 1 ] && ! swift package clean; then
    echo "FAIL clean (swift package clean failed: the build can't be from clean)" >>"$out"
    cat "$out"
    exit 1
fi
# The library the test processes load so that they play no alert sounds: a test that presses a key nothing handles beeps
# as the app would (tools/silent-alerts).
silent_alerts="$PWD/build/silent-alerts.dylib"
build_all() {
    swift build --build-tests &&
        xcrun clang -Wall -Wextra -fblocks -dynamiclib -framework AudioToolbox \
            -o "$silent_alerts" tools/silent-alerts/silent-alerts.c
}
WARN_FAILS=1 step build 'error:|warning:' build_all
build_failed="$failed"

# The windowless explorer suites (FTAppKitTests' ExplorerWindowlessTests) spread over this many processes in a full
# run, two for every three performance cores: each runs one test at a time, and is about a core while it does.
default_windowless_processes() {
    local cores
    cores="$(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || sysctl -n hw.physicalcpu)"
    echo $((cores * 2 / 3 > 3 ? cores * 2 / 3 : 3))
}
windowless_processes="${FILETRAIL_WINDOWLESS_PROCESSES:-$(default_windowless_processes)}"

# Each windowless suite's seconds in the last run that had them, for the next run's groups. In build/, so a clean build
# starts again from the number of tests.
windowless_times="$logs/windowless-times.txt"

# The windowless suites in `windowless_processes` groups of about the same time each, one filter a line. A suite with
# no time yet counts as its tests at the others' average.
windowless_groups() {
    run_bundle FTAppKitTests --list-tests 2>/dev/null |
        awk -F/ -v times="$windowless_times" '
            BEGIN { while ((getline line < times) > 0) { split(line, f, " "); seconds[f[2]] = f[1] } }
            $1 == "FTAppKitTests.ExplorerWindowlessTests" && NF > 2 { count[$2]++ }
            END {
                for (suite in count) if (suite in seconds) { known += seconds[suite]; tests += count[suite] }
                average = tests ? known / tests : 1
                for (suite in count) print (suite in seconds ? seconds[suite] : count[suite] * average), suite
            }' |
        sort -k1,1nr -k2,2 |
        awk -v n="$windowless_processes" '
            { best = 0; for (i = 1; i < n; i++) if (load[i] < load[best]) best = i
              load[best] += $1; names[best] = names[best] (names[best] == "" ? "" : "|") $2 }
            END { for (i = 0; i < n; i++) if (names[i] != "") print "ExplorerWindowlessTests/(" names[i] ")/" }'
}

# record_windowless_times <dir>: each suite's time, from the results file of each windowless process there.
record_windowless_times() {
    awk '/<testcase / {
            split($0, f, "\"")
            split(f[2], names, ".")
            seconds[names[3]] += f[6]
        }
        END { for (name in seconds) print seconds[name], name }' "$1"/FTAppKitTests-windowless-*.xml >"$windowless_times"
}

# run_bundle <test target> <testing helper options...>: one test bundle in a process of its own, as `swift test` runs
# it (Swift Testing; the package has no XCTest tests).
run_bundle() {
    local target="$1" platform
    shift
    platform="$(xcrun --show-sdk-platform-path)/Developer"
    DYLD_INSERT_LIBRARIES="$silent_alerts" DYLD_LIBRARY_PATH="$PWD/.build/debug:$platform/usr/lib" \
        DYLD_FRAMEWORK_PATH="$platform/Library/Frameworks:$platform/Library/PrivateFrameworks" \
        "$(dirname "$(xcrun --find swift)")/../libexec/swift/pm/swiftpm-testing-helper" \
        --test-bundle-path ".build/debug/$target.xctest/Contents/MacOS/$target" --testing-library swift-testing "$@"
}

# watch_stalls <log> <pid>: while the test process started as <pid> runs, a log that hasn't grown for
# FILETRAIL_STALL_SECONDS (10) has the process's threads sampled into <log>'s name with .stall-<n>.txt, at most three
# times, and a line in the log saying so: a stall then shows where every thread waits, not only the timeouts it causes.
watch_stalls() {
    local log="$1" pid="$2" last=-1 still=0 taken=0 size helper child
    while kill -0 "$pid" 2>/dev/null && [ "$taken" -lt 3 ]; do
        sleep 1
        size="$(stat -f %z "$log" 2>/dev/null || echo 0)"
        if [ "$size" != "$last" ]; then
            last="$size"
            still=0
            continue
        fi
        still=$((still + 1))
        [ "$still" -lt "${FILETRAIL_STALL_SECONDS:-10}" ] && continue
        # The testing helper is the process started or a child of it; another worktree's has the same arguments.
        helper=""
        for child in "$pid" $(pgrep -P "$pid"); do
            if ps -o command= -p "$child" 2>/dev/null | grep -q swiftpm-testing-helper; then
                helper="$child"
                break
            fi
        done
        [ -z "$helper" ] && continue
        taken=$((taken + 1))
        sample "$helper" 3 -file "${log%.log}.stall-$taken.txt" >/dev/null 2>&1
        # Only when there is one to point at: the process may have ended, or `sample` not be there.
        if [ -s "${log%.log}.stall-$taken.txt" ]; then
            echo "ci.sh: no output for ${still} s; the process's threads are in $(basename "${log%.log}").stall-$taken.txt" >>"$log"
        else
            echo "ci.sh: no output for ${still} s; its threads couldn't be sampled" >>"$log"
        fi
        still=0
        last="$(stat -f %z "$log" 2>/dev/null || echo 0)"
    done
}

# A --scope run: `swift test` from the toolchain itself, as /usr/bin/swift is one of the system's programs, which drop
# the DYLD_ variables.
scoped_tests() {
    DYLD_INSERT_LIBRARIES="$silent_alerts" "$(xcrun --find swift)" test --filter "$scope"
}

# A full run, or `bundles` if some are named: the test bundles side by side, each in its own process, and the windowless
# suites over several. Each process writes its log and results under build/logs/bundles/; the logs are put together into
# test.log.
full_tests() {
    local dir="$logs/bundles" names=() pids=() i name status=0 group
    # The build step has built the tests.
    rm -rf "$dir"
    mkdir -p "$dir"
    # Background processes ignore Ctrl-C, so they are stopped here.
    trap 'kill ${pids[*]-} 2>/dev/null; stop_following; exit 130' INT TERM HUP
    selected() { [ -z "$bundles" ] || [[ " $bundles " == *" $1 "* ]]; }
    # start <log name> <test target> <testing helper options...>
    start() {
        local name="$1"
        shift
        names+=("$name")
        follow_tests "$dir/$name.log"
        # Opened to be added to, after being emptied: `watch_stalls` writes its note into the same log, and a process
        # that wrote from where it had got to would write over the note.
        : >"$dir/$name.log"
        # The calls that ended the process (tools/silent-alerts), named below for one that stopped before its summary;
        # the threads of one whose wait gave up (FILETRAIL_WAIT_SAMPLES, the windowless harness's `waitUntil`).
        FILETRAIL_EXIT_LOG="$dir/$name.exit.txt" FILETRAIL_WAIT_SAMPLES="$dir" run_bundle "$@" --xunit-output "$dir/$name.xml" >>"$dir/$name.log" 2>&1 &
        pids+=($!)
        watch_stalls "$dir/$name.log" "$!" &
        disown $!
    }
    # finish <index>: waits for that process once; a failed one fails the run.
    finish() {
        [ -z "${pids[$1]}" ] && return
        if ! wait "${pids[$1]}"; then
            status=1
            echo "${names[$1]}: the test process failed" >>"$dir/${names[$1]}.log"
        fi
        pids[$1]=""
    }
    i=0
    if selected FTAppKitTests; then
        while IFS= read -r group; do
            i=$((i + 1))
            start "FTAppKitTests-windowless-$i" FTAppKitTests --filter "$group"
        done < <(windowless_groups)
        if [ "$i" -eq 0 ]; then
            echo "scripts/ci.sh: no windowless suites found (failed)"
            return 1
        fi
    fi
    # FTFoundationTests first, beside the windowless processes only (about a core each): run beside every bundle at
    # once, the run was no faster.
    if selected FTFoundationTests; then
        start FTFoundationTests FTFoundationTests
        finish $((${#pids[@]} - 1))
    fi
    selected FTAppKitTests && start FTAppKitTests FTAppKitTests --skip 'ExplorerWindowlessTests/'
    selected FTOperationsTests && start FTOperationsTests FTOperationsTests
    for i in "${!pids[@]}"; do finish "$i"; done
    # FTFileSystemTests last, with nothing beside it: its folder watches and disk images wait on the system's own daemons,
    # which fall seconds behind on a Mac kept busy by the others.
    if selected FTFileSystemTests; then
        start FTFileSystemTests FTFileSystemTests
        finish $((${#pids[@]} - 1))
    fi
    stop_following
    selected FTAppKitTests && record_windowless_times "$dir"
    for name in "${names[@]}"; do
        echo "== $name"
        cat "$dir/$name.log"
    done
    return "$status"
}

# The format lint runs beside the tests: it only reads the sources, and takes about a core for several seconds. Its
# line goes in the summary after the tests'.
format_out="$logs/.ci-format-summary"
(
    out="$format_out"
    : >"$out"
    failed=0
    # No new path read back from a file URL (scripts/lib/path-readbacks.sh). Over all of Sources/ in every run, a
    # scoped or affected one too: it takes a tenth of a second, and its allow-list is checked whole.
    step url-paths '.' path_readbacks Sources scripts/lib/url-path-readbacks.txt
    if { [ -n "$scope" ] || [ "$affected" = 1 ]; } && ! changed_files | grep -qx '.swift-format'; then
        # A scoped or affected run lints only the Swift files the last commit changed and those changed since, new ones
        # included (`changed_files`); a full run, or a change to the lint's rules in .swift-format, lints everything.
        changed=()
        while IFS= read -r f; do [ -f "$f" ] && changed+=("$f"); done < <(
            changed_files | grep -E '^((Sources|Tests|tools)/.*\.swift|Package\.swift)$'
        )
        if [ "${#changed[@]}" -gt 0 ]; then
            step format 'error:|warning:' xcrun swift-format lint --strict "${changed[@]}"
        else
            echo "PASS format (no changed files)" >>"$out"
        fi
    else
        step format 'error:|warning:' xcrun swift-format lint --strict -r Sources Tests tools Package.swift
    fi
    exit "$failed"
) &
format_pid=$!
# A background process ignores Ctrl-C, so the lint is stopped with the run.
trap 'if [ -n "$format_pid" ]; then pkill -P "$format_pid"; kill "$format_pid"; fi 2>/dev/null; echo "stopped" >&2; exit 130' INT

# What a failed test step reports: not a test that passes with "Fatal" or "error:" in its name, nor the system's
# sandbox_extension_consume lines.
test_failures='^error:|: error: |^✘|Fatal error:|: the test process failed$'

if [ "$build_failed" = 1 ]; then
    : >"$logs/test.log"
    echo "SKIP test (the build failed)" >>"$out"
elif [ -n "$scope" ]; then
    rm -f "$logs/test.log"
    follow_tests "$logs/test.log"
    step test "$test_failures" scoped_tests
    stop_following
elif [ "$bundles" = none ]; then
    rm -rf "$logs/bundles"
    : >"$logs/test.log"
    echo "PASS test (nothing affected)" >>"$out"
else
    export logs windowless_processes windowless_times bundles silent_alerts
    export -f full_tests run_bundle watch_stalls windowless_groups record_windowless_times test_lines follow_tests \
        stop_following
    step test "$test_failures" bash -c full_tests
fi
# Test counts, from Swift Testing's summaries.
clean_log="$(sed $'s/\x1b\\[[0-9;]*m//g' "$logs/test.log")"
# A test process that stopped silently exits 0 with no summary: that is a failure, not a pass. A full run has one summary
# per process (the bundle logs), a scoped one a summary from Swift Testing, whichever bundles the filter matched.
summaries="$(echo "$clean_log" | grep -cE '^(✔|✘) Test run with')"
expected_summaries=1
if [ -z "$scope" ] && [ -d "$logs/bundles" ]; then
    expected_summaries="$(find "$logs/bundles" -name '*.log' | wc -l | tr -d ' ')"
fi
[ "$bundles" = none ] && expected_summaries=0
[ "$build_failed" = 1 ] && expected_summaries=0
# A filter that matches no test passes with nothing checked: that is a failure too.
if [ -n "$scope" ] && ! ran_some_tests "$logs/test.log" && grep -q '^PASS test ' "$out"; then
    failed=1
    sed -i '' 's/^PASS test /FAIL test /' "$out"
    echo "no test matches --scope $scope" >>"$out"
elif [ "$summaries" -lt "$expected_summaries" ] && grep -q '^PASS test ' "$out"; then
    failed=1
    sed -i '' 's/^PASS test /FAIL test /' "$out"
    echo "the test processes ended with $summaries \"Test run with\" summaries, $expected_summaries expected: one stopped silently" >>"$out"
    # Which one, and what ended it.
    if [ -z "$scope" ] && [ -d "$logs/bundles" ]; then
        for bundle_log in "$logs"/bundles/*.log; do
            # Counted, not `grep -q`: under pipefail its early exit fails the pipe and would name a bundle that summed up.
            [ "$(sed $'s/\x1b\\[[0-9;]*m//g' "$bundle_log" | grep -cE '^(✔|✘) Test run with')" -gt 0 ] && continue
            exit_log="${bundle_log%.log}.exit.txt"
            if [ -s "$exit_log" ]; then
                echo "$(basename "${bundle_log%.log}") stopped before its summary; the calls that ended it: bundles/$(basename "$exit_log") in the kept logs" >>"$out"
            else
                echo "$(basename "${bundle_log%.log}") stopped before its summary, without exiting (a crash or a signal)" >>"$out"
            fi
        done
    fi
fi
# The next run clears these logs, so a failed run's are kept, and the crash reports of the test processes named.
if grep -q '^FAIL test ' "$out"; then
    kept="$logs/failed-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$kept"
    cp "$logs/test.log" "$kept/" 2>/dev/null
    [ -z "$scope" ] && [ -d "$logs/bundles" ] && cp -R "$logs/bundles" "$kept/"
    echo "logs kept in $kept" >>"$out"
    find "$kept" -name '*.stall-*.txt' 2>/dev/null | sed 's/^/a test process stalled; its threads: /' >>"$out"
    find "$kept" -name 'wait-*.txt' 2>/dev/null | sed 's/^/a wait gave up; the threads then: /' >>"$out"
    find "$HOME/Library/Logs/DiagnosticReports" -name 'swiftpm-testing-helper-*.ips' -newer "$started" 2>/dev/null |
        sed 's/^/crash report since the run began: /' >>"$out"
    # The five latest are enough.
    ls -dt "$logs"/failed-* | tail -n +6 | while IFS= read -r old; do rm -rf "$old"; done
fi
passed="$(echo "$clean_log" | grep -E '^✔ Test run with' | grep -oE 'with [0-9]+' | awk '{s += $2} END {print s + 0}')"
failed_tests="$(echo "$clean_log" | grep -E '^✘ Test run with' | grep -oE 'with [0-9]+' | awk '{s += $2} END {print s + 0}')"
echo "tests: $passed in passing runs, $failed_tests in failing runs" >>"$out"
# Without the fixture trees the tests that read them are skipped, which a passing run would not show.
fixtures="${FILETRAIL_DEV_CACHE:-$HOME/Library/Caches/filetrail-dev}/fixtures"
for tree in names lighthouse large; do
    if [ ! -f "$fixtures/$tree/.fixture-version" ]; then
        echo "note: the fixture trees aren't built ($fixtures/$tree is missing), so the tests that read them were skipped: run bun tools/fixtures/generate.ts" >>"$out"
        break
    fi
done

wait "$format_pid" || failed=1
format_pid=""
cat "$format_out" >>"$out"
rm -f "$format_out"

if [ "$full" = 1 ]; then
    # The release build's output is in build-app.sh's own log: a warning there fails the step.
    app_check() {
        scripts/build-app.sh release && test -d "build/File Trail.app/Contents/MacOS" || return 1
        if grep -q 'warning:' build/logs/build-app.log; then
            sed $'s/\x1b\\[[0-9;]*m//g' build/logs/build-app.log | grep 'warning:'
            return 1
        fi
    }
    step app 'error:|warning:|No such file' app_check
fi

head -200 "$out"
exit "$failed"
