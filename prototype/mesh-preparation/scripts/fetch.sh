#!/bin/zsh
# Fetch pinned sources into git-ignored build/: Manifold-Swift (with Manifold, Clipper2, oneTBB) and PMP (only for the fallback).
# Manifold gets one patch: sdf.cpp passes the distance function by value, so every sample copies the Swift closure and all
# threads fight over its reference count. Passing it by reference changes no results. Same code in Manifold v4.0.0.
set -e
cd "${0:A:h:h}"
swift=build/fetch/manifold-swift
if [[ $(git -C $swift rev-parse HEAD 2>/dev/null) != fd2c72caba9ddb7bbc0c599af5e0888254e24492 || ! -f $swift/External/manifold/src/sdf.cpp ]]; then
  rm -rf $swift
  timeout -k 5 600 git clone -q -c advice.detachedHead=false --depth 1 -b 1.2.1 --recurse-submodules --shallow-submodules https://github.com/tomasf/manifold-swift.git $swift
fi
[[ -n $UNPATCHED ]] || sed -i '' -E '100,160s/double level, std::function<double\(vec3\)> sdf\)/double level, const std::function<double(vec3)>\& sdf)/' $swift/External/manifold/src/sdf.cpp
pin=2e24fdd5f7e178ae260b80b5496ce5073f65ef5c
dir=build/fetch/pmp-library
[[ $(git -C $dir rev-parse HEAD 2>/dev/null) == $pin && -d $dir/src/pmp ]] && exit 0
mkdir -p $dir && git -C $dir init -q
timeout -k 5 300 git -C $dir fetch -q --depth 1 https://github.com/pmp-library/pmp-library.git $pin
git -C $dir checkout -q --detach FETCH_HEAD
