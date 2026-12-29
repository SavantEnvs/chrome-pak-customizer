#!/usr/bin/env bash
# mayhem/test.sh — runs the `pak` binary build.sh built with upstream's normal flags and asserts
# known-answer behaviour: pack an index into a pak and compare byte-for-byte with a hand-computed
# pak, unpack it and check the file names/contents/index, and repack (v4 and v5 with an alias).
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
cd "$SRC"
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{ "results": { "tool": { "name": "$tool" },
  "summary": { "tests": $tests, "passed": $passed, "failed": $failed, "pending": $pending, "skipped": $skipped, "other": $other } } }
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}
PAK="$SRC/mayhem/build-test/pak"
[ -x "$PAK" ] || { echo "missing $PAK (build.sh bug)" >&2; emit_ctrf cmdline 0 1; exit 1; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
passed=0; failed=0
check() { # name, expected, actual
  if [ "$2" == "$3" ]; then passed=$((passed+1)); else failed=$((failed+1)); echo "FAIL $1: expected [$2] got [$3]" >&2; fi
}
hex() { od -An -tx1 -v "$1" | tr -d ' \n'; }

mkdir "$W/in"
printf 'hello' > "$W/in/a.bin"
printf '<html>hi</html>' > "$W/in/b.html"
printf '[Global]\r\nversion=4\r\nencoding=1\r\n\r\n[Resources]\r\n1=a.bin\r\n2=b.html\r\n' > "$W/in/idx4.ini"

out=$("$PAK" -p "$W/in/idx4.ini" "$W/v4.pak"); check "pack v4 exit" 0 $?
check "pack v4 reports size" 1 "$(grep -c '^pak size: 47$' <<<"$out")"
check "pack v4 bytes" \
  "04000000""02000000""01""0100""1b000000""0200""20000000""0000""2f000000""68656c6c6f""3c68746d6c3e68693c2f68746d6c3e" \
  "$(hex "$W/v4.pak")"

"$PAK" -u "$W/v4.pak" "$W/un4" >/dev/null; check "unpack v4 exit" 0 $?
check "unpacked file 1" "hello" "$(cat "$W/un4/1" 2>/dev/null)"
check "unpacked file 2 gets .html" "<html>hi</html>" "$(cat "$W/un4/2.html" 2>/dev/null)"
check "unpacked index" \
  "$(printf '[Global]\r\nversion=4\r\nencoding=1\r\n\r\n[Resources]\r\n1=1\r\n2=2.html\r\n' | od -An -tx1 -v | tr -d ' \n')" \
  "$(hex "$W/un4/pak_index.ini")"
"$PAK" -p "$W/un4/pak_index.ini" "$W/v4b.pak" >/dev/null
check "repack v4 identical" 1 "$(cmp -s "$W/v4.pak" "$W/v4b.pak" && echo 1 || echo 0)"

printf '[Global]\r\nversion=5\r\nencoding=1\r\n\r\n[Resources]\r\n1=a.bin\r\n2=b.html\r\n\r\n[Alias]\r\n7=1\r\n' > "$W/in/idx5.ini"
"$PAK" -p "$W/in/idx5.ini" "$W/v5.pak" >/dev/null; check "pack v5 exit" 0 $?
check "v5 header" "05000000""01""000000""0200""0100" "$(hex "$W/v5.pak" | cut -c1-24)"
check "v5 size" 54 "$(stat -c %s "$W/v5.pak")"
"$PAK" -u "$W/v5.pak" "$W/un5" >/dev/null; check "unpack v5 exit" 0 $?
check "v5 alias in index" 1 "$(grep -c '^7=1' "$W/un5/pak_index.ini")"
"$PAK" -p "$W/un5/pak_index.ini" "$W/v5b.pak" >/dev/null
check "repack v5 identical" 1 "$(cmp -s "$W/v5.pak" "$W/v5b.pak" && echo 1 || echo 0)"

printf 'XXXX' > "$W/bad.pak"
"$PAK" -u "$W/bad.pak" "$W/unbad" >/dev/null; check "unknown version rejected" 2 $?

emit_ctrf pak-cmdline "$passed" "$failed"
