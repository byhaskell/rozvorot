#!/bin/zsh
# ./test.sh [core|window]: без аргументу обидва набори паралельно
set -e
cd "${0:h}"
mkdir -p build/Web
cp Web/* build/Web/
core=(Sources/Library.swift Sources/PageReader.swift Sources/Translator.swift Sources/Prompt.swift)

run() {
  local name=$1; shift
  swiftc -swift-version 5 -parse-as-library $@ Tests/Support.swift -o build/$name-tests && build/$name-tests
}

core() { run core $core Tests/CoreTests.swift }
window() { run window $core Sources/ReaderWindow.swift Tests/WindowTests.swift }

if [[ -n $1 ]]; then
  $1
else
  core > build/core.log 2>&1 & c=$!
  window > build/window.log 2>&1 & w=$!
  failed=0
  wait $c || failed=1
  wait $w || failed=1
  cat build/core.log build/window.log
  exit $failed
fi
