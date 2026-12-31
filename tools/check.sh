#!/bin/sh
# All checks side by side; the result is 0 only if everything is fine.
cd "$(dirname "$0")/.." || exit 1
LUA=${LUA:-.tools/lua5.1.exe}
PYTHON=${PYTHON:-python}
out=$(mktemp -d)
luacheck GoblinDash -q >"$out/1" 2>&1 & p1=$!
"$LUA" tests/addon_test.lua >"$out/2" 2>&1 & p2=$!
"$LUA" tests/world_test.lua 1 50 >"$out/3" 2>&1 & p3=$!
"$LUA" tests/world_test.lua 51 50 >"$out/4" 2>&1 & p4=$!
"$LUA" tests/world_test.lua 101 50 >"$out/5" 2>&1 & p5=$!
"$LUA" tests/world_test.lua 151 50 >"$out/6" 2>&1 & p6=$!
"$PYTHON" -I tools/release.py --check >"$out/7" 2>&1 & p7=$!
bad=0
for p in $p1 $p2 $p3 $p4 $p5 $p6 $p7; do wait "$p" || bad=1; done
cat "$out"/*
rm -r "$out"
[ $bad = 0 ] && echo "All good" || echo "FAILED"
exit $bad
