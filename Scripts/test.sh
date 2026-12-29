#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift run CoreChecks
node --test Tests/Browser/*.test.js
