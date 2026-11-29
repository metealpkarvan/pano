#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

swiftc -swift-version 5 -o "$scratch/pano-tests" \
    Sources/Archive.swift Sources/ClipboardModel.swift Tests/Regression.swift
"$scratch/pano-tests"
