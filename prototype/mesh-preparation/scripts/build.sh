#!/bin/zsh
# Build the Mac command-line tool and print its path.
cd "${0:A:h:h}"
scripts/fetch.sh
timeout -k 5 900 swift build -c release --cache-path build/spm-cache > build/swift-build.log 2>&1 || { grep -E "error:" build/swift-build.log | grep -vE "CompileC|SwiftCompile" | cut -c1-400 | sort -u >&2; exit 1; }
echo .build/out/Products/Release/meshprep-cli
