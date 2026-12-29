#!/usr/bin/env bash
# mayhem/build.sh — builds the sanitized `pak` CLI, the three libFuzzer harnesses (+ -standalone
# reproducers) and, with the project's NORMAL flags, the `pak` binary mayhem/test.sh runs.
# Compiles upstream's sources directly (same set CMake's aux_source_directory picks up).
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS CC LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"
LIBSRCS="pak_file.c pak_file_io.c pak_get_file_type.c pak_header.c pak_pack.c"
B="$SRC/mayhem/build-fuzz"
T="$SRC/mayhem/build-test"
rm -rf "$B" "$T"; mkdir -p "$B/cli" "$B/lib" "$T"

# 1) the project, sanitized + DWARF 3. lib objects also carry SanCov for libFuzzer.
for f in $LIBSRCS; do
  $CC $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -c "$f" -o "$B/lib/${f%.c}.o" &
  $CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$f" -o "$B/cli/${f%.c}.o" &
done
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c main.c -o "$B/cli/main.o" &
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.c -o "$B/lsan_off.o" &
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$B/standalone_main.o" &
wait

# legacy target `pak`: the CLI, run as `pak -u @@ out`
$CC $SANITIZER_FLAGS $DEBUG_FLAGS "$B"/cli/*.o "$B/lsan_off.o" -o "$SRC/pak"

# 2) harnesses, fuzzer + standalone
for h in fuzz_pak_parse fuzz_pak_unpack fuzz_pak_pack; do
  $CC $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -I"$SRC" -c "mayhem/$h.c" -o "$B/$h.o"
  $CC $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "$B/$h.o" "$B"/lib/*.o "$B/lsan_off.o" -o "$SRC/$h"
  $CC $SANITIZER_FLAGS $DEBUG_FLAGS "$B/$h.o" "$B/standalone_main.o" "$B"/lib/*.o "$B/lsan_off.o" -o "$SRC/$h-standalone"
done

# 3) test-suite binary: upstream's normal flags (no sanitizers, no -gdwarf-3)
$CC -O2 $COVERAGE_FLAGS *.c -o "$T/pak"
