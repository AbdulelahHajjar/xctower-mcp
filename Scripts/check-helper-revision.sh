#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
base=$(git rev-parse --verify "$1^{commit}")
contract=Sources/Core/ApprovalInstallation.swift
if ! git cat-file -e "$base:$contract" 2>/dev/null; then
    echo "First split helper release."
    exit 0
fi
if git diff --quiet "$base" HEAD -- Sources/Core Sources/approver Sources/XCTowerApprover Resources/Approver.plist; then
    exit 0
fi
revision() {
    git show "$1:$contract" | sed -nE 's/^ *package static let revision = ([0-9]+)$/\1/p'
}
old=$(revision "$base")
new=$(revision HEAD)
if [[ ! "$old" =~ ^[0-9]+$ || ! "$new" =~ ^[0-9]+$ || "$new" -le "$old" ]]; then
    echo "Helper inputs changed. Increment ApprovalInstallation.revision before shipping." >&2
    exit 1
fi
