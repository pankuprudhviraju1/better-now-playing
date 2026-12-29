#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc Sources/Controller/PopoverDismissal.swift Tests/Popover/main.swift -o .build/PopoverChecks
.build/PopoverChecks
