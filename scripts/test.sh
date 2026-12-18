#!/usr/bin/env bash
# Builds the UI-free core with its checks and runs them. No Xcode project or simulator needed.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 6 -O -o .build/core-tests FilterWall/Core/*.swift FilterWall/Localization/*.swift Tests/main.swift
.build/core-tests
