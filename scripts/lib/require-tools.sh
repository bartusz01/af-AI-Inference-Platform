#!/usr/bin/env bash
# Check that external tools are installed. Source this file, do not run it.

# Usage: require_tools <command>...   Reports every missing command, then fails.
require_tools() {
  local tool missing=0
  for tool in "$@"; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      echo "ERROR: '${tool}' is not installed or not on PATH. See docs/ci.md, \"Run the checks locally\"." >&2
      missing=1
    fi
  done
  return "$missing"
}
