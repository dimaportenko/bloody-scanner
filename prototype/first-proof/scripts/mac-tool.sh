#!/bin/zsh
# Build mac/scantool.swift if it changed, then run it with the arguments given.
set -e
here=${0:A:h:h}
bin=$here/build/scantool
mkdir -p "$here/build"
if [[ ! -x $bin || $here/mac/scantool.swift -nt $bin ]]; then
  cp "$here/mac/scantool.swift" "$here/build/main.swift"
  xcrun swiftc -O -swift-version 5 -suppress-warnings -o "$bin" "$here/build/main.swift"
fi
exec "$bin" "$@"
