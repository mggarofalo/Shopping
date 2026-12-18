#!/usr/bin/env bash

set -euo pipefail

repository_root="$(git rev-parse --show-toplevel)"
cd "$repository_root"

if [[ -n "$(git status --porcelain)" ]]; then
    echo "ShoppingFull must run from a clean worktree so its result belongs to one exact commit." >&2
    exit 1
fi

worker_count="${SHOPPING_FULL_WORKERS:-2}"
case "$worker_count" in
    1) parallel_testing=NO ;;
    2) parallel_testing=YES ;;
    *) echo "SHOPPING_FULL_WORKERS must be 1 or 2." >&2; exit 1 ;;
esac

commit_sha="$(git rev-parse HEAD)"
# Fail before simulator startup or compilation when pinned compilers reject this SHA.
python3 .github/scripts/staged_validation.py gate
receipt_token="$(python3 .github/scripts/staged_validation.py reserve "$commit_sha")"
release_receipts() {
    local exit_code="$?"
    trap - EXIT
    local release_code=0
    (cd "$repository_root" && python3 .github/scripts/staged_validation.py release "$commit_sha" "$receipt_token") || release_code="$?"
    if [[ "$exit_code" -eq 0 ]]; then exit_code="$release_code"; fi
    exit "$exit_code"
}
trap release_receipts EXIT
python3 .github/scripts/require-full-preflight.py "$commit_sha" --pinned-canary
if [[ "$(git rev-parse HEAD)" != "$commit_sha" || -n "$(git status --porcelain)" ]]; then
    echo "Source changed during Full preflight; restart validation." >&2
    exit 1
fi

git_common_dir="$(cd "$(git rev-parse --git-common-dir)" && pwd)"
history_root="$git_common_dir/shopping-test-timings/$commit_sha"
mkdir -p "$history_root"
reports="$(mktemp -d "$history_root/$(date -u +%Y%m%dT%H%M%SZ).XXXXXX")"
export SHOPPING_TIMING_SHA="$commit_sha"
# Resolve the simulator by name: device IDs change whenever a runtime is replaced.
simulator_name="${SHOPPING_SIMULATOR_NAME:-iPhone 18 Pro}"
read -r simulator_id simulator_state < <(xcrun simctl list devices available -j | python3 -I -c '
import json, sys
name = sys.argv[1]
found = [d for devices in json.load(sys.stdin)["devices"].values() for d in devices if d["name"] == name]
print(found[0]["udid"], found[0].get("state", "")) if len(found) == 1 else print()
' "$simulator_name") || true
if [[ -z "${simulator_id:-}" ]]; then
    echo "Need exactly one available simulator named '$simulator_name'; set SHOPPING_SIMULATOR_NAME." >&2
    exit 1
fi
artifacts="$(mktemp -d "${TMPDIR:-/tmp}/shopping-full-${commit_sha}.XXXXXX")"
result_bundle="$artifacts/Results.xcresult"
snapshot_root="$(mktemp -d "${TMPDIR:-/tmp}/shopping-full-source-${commit_sha}.XXXXXX")"
timing="$repository_root/.github/scripts/test-timing.py"
summary="$repository_root/.github/scripts/summarize-xcresult.sh"
phases="$reports/Phases.jsonl"
"$timing" init --plan ShoppingFull --json "$reports/Metadata.json"

finish() {
    local exit_code="$?"
    trap - EXIT
    set +e
    "$timing" run --phases "$phases" --phase summary -- \
        "$summary" \
        ShoppingFull "$result_bundle" "$artifacts/Build.log" "$artifacts/Test.log" \
        "$reports/Summary.md" "$reports/Summary.json" \
        "$artifacts/BuildSeconds.txt" "$artifacts/TestSeconds.txt"
    "$timing" report --plan ShoppingFull --metadata "$reports/Metadata.json" \
        --phases "$phases" --result "$result_bundle" \
        --json "$reports/Timing.json" --markdown "$reports/Timing.md"
    echo "ShoppingFull timing history: $reports"
    echo "ShoppingFull temporary artifacts: $artifacts"
    rm -rf "$snapshot_root"
    # A simulator left booted keeps growing (PosterBoard caches); shut down the one this run booted.
    if [[ "$simulator_state" != Booted ]]; then
        xcrun simctl shutdown "$simulator_id" >/dev/null 2>&1 || echo "Could not shut down simulator $simulator_id." >&2
    fi
    local release_code=0
    (cd "$repository_root" && python3 .github/scripts/staged_validation.py release "$commit_sha" "$receipt_token") || release_code="$?"
    if [[ "$exit_code" -eq 0 ]]; then exit_code="$release_code"; fi
    exit "$exit_code"
}
trap finish EXIT

# Keep Git provenance available to the app build without modifying the source worktree.
"$timing" run --phases "$phases" --phase snapshot -- bash -euo pipefail -c \
    'git clone --shared --no-checkout "$1" "$2"; git -C "$2" checkout --detach "$3"' \
    bash "$repository_root" "$snapshot_root" "$commit_sha"
cd "$snapshot_root"
# Run the committed helpers even if the original worktree changes during validation.
timing="$snapshot_root/.github/scripts/test-timing.py"
summary="$snapshot_root/.github/scripts/summarize-xcresult.sh"
"$timing" run --phases "$phases" --phase simulator -- \
    xcrun simctl bootstatus "$simulator_id" -b
"$timing" run --phases "$phases" --phase build --record-command \
    --log "$artifacts/Build.log" --seconds "$artifacts/BuildSeconds.txt" -- \
    xcodebuild build-for-testing -project Shopping.xcodeproj -scheme Shopping \
    -testPlan ShoppingFull -destination "platform=iOS Simulator,id=${simulator_id}" \
    -derivedDataPath "$snapshot_root/DerivedData"
"$timing" run --phases "$phases" --phase test --record-command \
    --log "$artifacts/Test.log" --seconds "$artifacts/TestSeconds.txt" -- \
    .github/scripts/with-system-text-size.py -- xcodebuild test-without-building -project Shopping.xcodeproj -scheme Shopping \
    -testPlan ShoppingFull -destination "platform=iOS Simulator,id=${simulator_id}" \
    -derivedDataPath "$snapshot_root/DerivedData" -resultBundlePath "$result_bundle" \
    -parallel-testing-enabled "$parallel_testing" -parallel-testing-worker-count "$worker_count"

cd "$repository_root"
if [[ "$(git rev-parse HEAD)" != "$commit_sha" || -n "$(git status --porcelain)" ]]; then
    echo "HEAD or the worktree changed while ShoppingFull was running; no pass was recorded." >&2
    exit 1
fi

attestation_directory="$git_common_dir/shopping-full-attestations"
mkdir -p "$attestation_directory"
{
    echo "sha=$commit_sha"
    echo "simulator=$simulator_id"
    echo "workers=$worker_count"
    echo "xcode=$(xcodebuild -version | tr '\n' ' ')"
    echo "passed_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "result_bundle=$result_bundle"
    echo "timing_report=$reports/Timing.json"
} > "$attestation_directory/$commit_sha"

echo "ShoppingFull passed for $commit_sha."
echo "After pushing this unchanged commit, run .github/scripts/dispatch-remote-shopping-full.sh."
