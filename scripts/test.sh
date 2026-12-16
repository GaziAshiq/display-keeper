#!/bin/zsh
# Run the unit tests. With only Apple's Command Line Tools installed, an
# incremental build sometimes loses the Swift Testing macro plugin
# ("plugin for module 'TestingMacros' not found"); a clean build fixes it.
cd "${0:A:h}/.."
out=$(swift test 2>&1); code=$?
if [[ $out == *"TestingMacros' not found"* ]]; then
  echo "stale build cache; retrying with a clean build..."
  rm -rf .build; swift test; exit $?
fi
print -r -- "$out"; exit $code
