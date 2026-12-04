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
#   -h, --help     - Show help
#

set -e

# Initialize variables
exit_status=0
total_tests=0
passed_tests=0
failed_tests=0
skipped_tests=0
test_pattern="*_test.rb"
verbose=false

for arg in "$@"; do
    case "$arg" in
        -v|--verbose)
            verbose=true
            ;;
        -h|--help)
            echo "Usage: test/run_tests.sh [-v|--verbose] [-h|--help]"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg (see --help)" >&2
            exit 1
            ;;
    esac
done

# Arrays to track test results
declare -a passed_files=()
declare -a failed_files=()
declare -a skipped_files=()

# Function to log messages, only printed in verbose mode
log_message() {
    if [[ $verbose == true ]]; then
        local message="$1"
        local timestamp=$(date "+%Y-%m-%d %H:%M:%S")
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
        local bar=$(printf '%*s' "$filled" '' | tr ' ' '#')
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

# Function to run a single test file
run_test_file() {
    local test_file="$1"
    local relative_path=${test_file#test/}

    log_message "Running: $relative_path"

    # Capture both stdout and stderr
    local output
    local status

    if output=$(SIMPLECOV_COMMAND_NAME="$test_file" bundle exec ruby -I test "$test_file" 2>&1); then
        status=0
    else
        status=$?
    fi

    check_test_result "$relative_path" "$output" "$status"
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

# Run each test file
# test_files=(test/solarwinds_apm/init_test/init_1_test.rb)
current_file=0
draw_progress
for test_file in $test_files; do
    current_file=$((current_file + 1))
    log_message "[$current_file/$total_files] Processing: $test_file"
    run_test_file "$test_file"
    draw_progress
done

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
