#!/usr/bin/env bash
# Copyright (c) SolarWinds, LLC.
# All rights reserved.
#
# This script runs all *_test.rb files in the test/ directory using bundle exec ruby -I test
# By default only the results are printed, including the output of failed test files.
#
# Usage: test/run_tests.sh [options]
# Options:
#   -v, --verbose  - Print all log messages and the output of every test file
#   -w, --worker N - Run N test files in parallel (default: number of CPUs)
#   -h, --help     - Show help
#

set -e

# Initialize variables
exit_status=0
total_tests=0
passed_tests=0
failed_tests=0
test_pattern="*_test.rb"
verbose=false
workers=$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)

while [[ $# -gt 0 ]]; do
    case "$1" in
        -v|--verbose)
            verbose=true
            ;;
        -w|--worker)
            if [[ ! ${2-} =~ ^[1-9][0-9]*$ ]]; then
                echo "$1 requires a positive number (see --help)" >&2
                exit 1
            fi
            workers=$2
            shift
            ;;
        -h|--help)
            echo "Usage: test/run_tests.sh [-v|--verbose] [-w|--worker N] [-h|--help]"
            exit 0
            ;;
        *)
            echo "Unknown option: $1 (see --help)" >&2
            exit 1
            ;;
    esac
    shift
done

# Arrays to track test results
declare -a passed_files=()
declare -a failed_files=()

# Function to log messages, only printed in verbose mode
log_message() {
    if [[ $verbose == true ]]; then
        local message="$1"
        local timestamp
        timestamp=$(date "+%Y-%m-%d %H:%M:%S")
        echo "[$timestamp] $message"
    fi
}

# Progress bar of finished test files, only shown in a terminal and when not in verbose mode
show_progress=false
if [[ $verbose == false && -t 1 ]]; then
    show_progress=true
fi

draw_progress() {
    if [[ $show_progress == true ]]; then
        local width=40
        local filled=$((total_tests * width / total_files))
        local bar
        bar=$(printf '%*s' "$filled" '' | tr ' ' '#')
        printf "\r\033[K[%-${width}s] %d/%d" "$bar" "$total_tests" "$total_files"
    fi
}

clear_progress() {
    if [[ $show_progress == true ]]; then
        printf '\r\033[K'
    fi
}

# Function to check test result and update counters
check_test_result() {
    local test_file="$1"
    local test_output="$2"
    local status="$3"

    total_tests=$((total_tests + 1))

    if [[ $status -eq 0 ]]; then
        passed_tests=$((passed_tests + 1))
        passed_files+=("$test_file")
        log_message "✅ PASSED: $test_file"
    else
        failed_tests=$((failed_tests + 1))
        failed_files+=("$test_file")
        exit_status=1
        clear_progress
        echo "❌ FAILED: $test_file (exit code: $status)"
    fi

    if [[ $verbose == true || $status -ne 0 ]]; then
        echo "$test_output"
    fi
}

# Runs in a worker process. Only the parent prints, so the output of parallel
# test files does not interleave: the worker saves it and reports start and finish.
# shellcheck disable=SC2317,SC2329 # invoked indirectly by xargs
run_test_file() {
    local test_file="$1"
    local status=0

    echo "start $test_file"
    SIMPLECOV_FINALIZE_MERGE=false SIMPLECOV_COMMAND_NAME="$test_file" bundle exec ruby -I test "$test_file" > "$results_dir/${test_file//\//_}" 2>&1 || status=$?
    echo "done $test_file $status"
}

# Setup logging
time=$(date "+%Y%m%d_%H%M")
export TEST_RUNS_FILE_NAME="./log/testrun_$time.log"

# Remove previous log files
rm -f ./log/*.log

# Clear SimpleCov resultset so coverage merges fresh across all test files
rm -f coverage/.resultset.json

log_message "=== SolarWinds APM Ruby Test Runner ==="
log_message "Test pattern: $test_pattern"
log_message "Ruby version: $(ruby -e 'print(RUBY_VERSION)'); $(bundle -v)"
log_message "Searching for test files matching: test/**/$test_pattern"
test_files=$(find test -name "$test_pattern" -type f | sort)

# Count total files to run
total_files=$(echo "$test_files" | wc -l | tr -d ' ')
log_message "Found $total_files test files to run"
log_message "Workers: $workers"

results_dir=$(mktemp -d)
export results_dir
export -f run_test_file

dispatcher_pid=

# Stop xargs and all the workers it started. The dispatcher runs in its own process
# group (whose id is its PID), so one kill reaches xargs, the worker shells and their
# ruby processes. They ignore SIGINT (inherited as asynchronous commands), so use TERM.
# shellcheck disable=SC2317,SC2329 # invoked indirectly by trap
stop_workers() {
    [[ -n $dispatcher_pid ]] || return 0
    kill -TERM -- "-$dispatcher_pid" 2>/dev/null || true
    wait "$dispatcher_pid" 2>/dev/null || true
    # xargs exits without waiting for its children: wait until the group is empty
    local tries=0
    while kill -0 -- "-$dispatcher_pid" 2>/dev/null && ((tries++ < 50)); do
        sleep 0.1
    done
    kill -KILL -- "-$dispatcher_pid" 2>/dev/null || true
    dispatcher_pid=
}

# shellcheck disable=SC2317,SC2329 # invoked indirectly by trap
on_signal() {
    trap '' INT TERM # ignore a second Ctrl+C while cleaning up
    clear_progress
    echo "Interrupted: stopping test workers..." >&2
    stop_workers
    exit "$1" # the EXIT trap then removes $results_dir
}

trap 'stop_workers; rm -rf "$results_dir"' EXIT
trap 'on_signal 130' INT
trap 'on_signal 143' TERM

events="$results_dir/events"
mkfifo "$events"

# Run the test files, $workers at a time. set -m gives the job its own process group.
set -m
# shellcheck disable=SC2016 # $1 expands in the child bash
xargs -n 1 -P "$workers" bash -c 'run_test_file "$1"' _ <<<"$test_files" >"$events" &
dispatcher_pid=$!
set +m

draw_progress
while read -r event test_file status; do
    if [[ $event == start ]]; then
        log_message "Running: ${test_file#test/}"
    else
        check_test_result "${test_file#test/}" "$(cat "$results_dir/${test_file//\//_}")" "$status"
        log_message "[$total_tests/$total_files] Finished: $test_file"
        draw_progress
    fi
done <"$events"
wait "$dispatcher_pid" || true
dispatcher_pid=
clear_progress

if [[ $total_tests -ne $total_files ]]; then
    exit_status=1
    echo "❌ Only $total_tests of $total_files test files finished"
fi

# The test processes only save their coverage results (see test/simplecov_helper.rb).
# Build the report once from all of them.
SIMPLECOV_COMMAND_NAME="run_tests" bundle exec ruby -e 'require "./test/simplecov_helper"' ||
    echo "⚠️  Could not rebuild the coverage report" >&2

# Generate summary
log_message ""
log_message "=== TEST EXECUTION SUMMARY ==="
log_message "Total files processed: $total_tests"
log_message "Passed: $passed_tests"
log_message "Failed: $failed_tests"
log_message "Success rate: $((passed_tests * 100 / total_tests))%"

if [[ ${#passed_files[@]} -gt 0 ]]; then
    log_message ""
    log_message "✅ PASSED FILES:"
    for file in "${passed_files[@]}"; do
        log_message "  - $file"
    done
fi

if [[ ${#failed_files[@]} -gt 0 ]]; then
    echo ""
    echo "❌ FAILED FILES:"
    for file in "${failed_files[@]}"; do
        echo "  - $file"
    done
fi

# Print summary to console
echo ""
echo "==================== FINAL SUMMARY ===================="
echo "Total Files: $total_tests | Passed: $passed_tests | Failed: $failed_tests"
echo "Success rate: $((passed_tests * 100 / total_tests))%"

if [[ $exit_status -eq 0 ]]; then
    echo "🎉 ALL TESTS PASSED!"
else
    echo "💥 SOME TESTS FAILED!"
fi

exit $exit_status
