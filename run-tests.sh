#!/usr/bin/env bash
# Runs the ready checks: capability audit, crush-test suite, CLI fixture
# tests, crush-pkg check. Expects a crush 0.13.0 toolchain (or set
# CRUSH_BIN), lexer-crush + text-crush checkouts (or set LEXER_SRC /
# TEXT_SRC), and a crush-test checkout (or set CRUSH_TEST_SRC).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
CRUSH_BIN="${CRUSH_BIN:-$HOME/workspace/crush-bin/crush-0.13.0-x86_64-unknown-linux-gnu}"
CRUSH_RUN="${CRUSH_RUN:-$CRUSH_BIN/crush-run}"
CRUSH_PKG="${CRUSH_PKG:-$CRUSH_BIN/crush-pkg}"
LEXER_SRC="${LEXER_SRC:-$HOME/workspace/lexer-crush/src}"
TEXT_SRC="${TEXT_SRC:-$HOME/workspace/text-crush/src}"
CRUSH_TEST_SRC="${CRUSH_TEST_SRC:-$HOME/workspace/crush-test/src}"

fail() { echo "FAIL: $*" >&2; exit 1; }

run_ready() {
    "$CRUSH_RUN" run -L "$LEXER_SRC" -L "$TEXT_SRC" --fs --fs-root "$ROOT" --max-steps 50000000 "$ROOT/src/ready.crush" -- "$@" < /dev/null
}

run_ready_stdin() {
    "$CRUSH_RUN" run -L "$LEXER_SRC" -L "$TEXT_SRC" --fs --fs-root "$ROOT" --max-steps 50000000 "$ROOT/src/ready.crush" -- "$@"
}

echo "=== 1. Capability audit on src/ready.crush ==="
CAPS_OUT="$("$CRUSH_RUN" caps -L "$LEXER_SRC" -L "$TEXT_SRC" "$ROOT/src/ready.crush")"
echo "$CAPS_OUT"
echo "$CAPS_OUT" | grep -qE -- "--fs(-read-only)?: fs\.exists, fs\.read" \
    || fail "caps must list exactly fs.exists, fs.read"
echo "$CAPS_OUT" | grep -qF -- "--polyglot" \
    && fail "caps must not list polyglot"
echo "$CAPS_OUT" | grep -qF -- "--process" \
    && fail "caps must not list process"
echo "$CAPS_OUT" | grep -qF -- "--time" \
    && fail "caps must not list time"
echo "OK: ready needs only fs.exists, fs.read"

echo ""
echo "=== 2. Running tests/test_ready.crush (powered by crush-test) ==="
"$CRUSH_RUN" run -L "$ROOT/src" -L "$LEXER_SRC" -L "$TEXT_SRC" -L "$CRUSH_TEST_SRC" --max-steps 50000000 "$ROOT/tests/test_ready.crush" < /dev/null

echo ""
echo "=== 3. CLI fixture tests ==="
OUT="$(run_ready 'READY nixpt/crush-ast#678 abc1234def5678 gates: lint, tests')"
[ "$OUT" = '{"repo":"nixpt/crush-ast","pr":678,"sha":"abc1234def5678","gates":["lint","tests"],"caveats":[]}' ] || fail "arg form must print exact JSON (got: $OUT)"
echo "OK: arg form"

OUT="$(run_ready tests/fixtures/valid-basic.txt)"
[ "$OUT" = '{"repo":"nixpt/crush-ast","pr":678,"sha":"abc1234def5678","gates":["lint","tests"],"caveats":[]}' ] || fail "file form must print exact JSON (got: $OUT)"
echo "OK: file form"

OUT="$(run_ready tests/fixtures/valid-caveats.txt)"
[ "$OUT" = '{"repo":"nixpt/pheobe","pr":30,"sha":"dca8628ba1c22cedab9b650bd518cfe919f8d1e1","gates":["unit","clippy","fmt"],"caveats":["flaky-net","needs-rebase"]}' ] || fail "caveats form must print exact JSON (got: $OUT)"
echo "OK: caveats form"

OUT="$(run_ready tests/fixtures/valid-abbrev-sha.txt)"
[ "$OUT" = '{"repo":"pranix/text-crush","pr":9,"sha":"0d951c4","gates":["ci"],"caveats":[]}' ] || fail "abbrev-sha form must print exact JSON (got: $OUT)"
echo "OK: abbrev-sha form"

OUT="$(printf '%s' 'READY nixpt/crush-ast#678 abc1234 gates: lint' | run_ready_stdin)"
[ "$OUT" = '{"repo":"nixpt/crush-ast","pr":678,"sha":"abc1234","gates":["lint"],"caveats":[]}' ] || fail "stdin form must print exact JSON (got: $OUT)"
echo "OK: stdin form"

OUT="$(printf '%s' 'READY nixpt/crush-ast#678 abc1234 gates: lint' | run_ready_stdin -)"
[ "$OUT" = '{"repo":"nixpt/crush-ast","pr":678,"sha":"abc1234","gates":["lint"],"caveats":[]}' ] || fail "explicit - stdin form must print exact JSON (got: $OUT)"
echo "OK: explicit - stdin form"

OUT="$(run_ready --check 'READY nixpt/crush-ast#678 abc1234 gates: lint')"
[ "$OUT" = "ok" ] || fail "--check valid must print ok (got: $OUT)"
echo "OK: --check valid"

for f in invalid-no-ready invalid-bad-repo invalid-bad-pr invalid-bad-sha invalid-empty-gates invalid-unknown-section; do
    if run_ready "tests/fixtures/$f.txt" > /tmp/ready-out.txt 2>&1; then
        fail "$f must exit 1"
    fi
    grep -qF "ready: error:" /tmp/ready-out.txt || fail "$f must print an error"
    if run_ready --check "tests/fixtures/$f.txt" > /tmp/ready-out.txt 2>&1; then
        fail "--check $f must exit 1"
    fi
    grep -qF "ready: error:" /tmp/ready-out.txt || fail "--check $f must print an error"
    echo "OK: $f exits 1 (parse + --check)"
done

grep -qF "line must start with READY" <(run_ready tests/fixtures/invalid-no-ready.txt 2>&1 || true) || fail "no-ready must name the fault"
grep -qF "repo must be owner/name" <(run_ready tests/fixtures/invalid-bad-repo.txt 2>&1 || true) || fail "bad-repo must name the fault"
grep -qF "pr must be an integer" <(run_ready tests/fixtures/invalid-bad-pr.txt 2>&1 || true) || fail "bad-pr must name the fault"
grep -qF "sha must be 7-40 hex characters" <(run_ready tests/fixtures/invalid-bad-sha.txt 2>&1 || true) || fail "bad-sha must name the fault"
grep -qF "gates list must not be empty" <(run_ready tests/fixtures/invalid-empty-gates.txt 2>&1 || true) || fail "empty-gates must name the fault"
grep -qF "unknown section 'notes'" <(run_ready tests/fixtures/invalid-unknown-section.txt 2>&1 || true) || fail "unknown-section must name the fault"
echo "OK: each fault names itself"

if printf '' | run_ready_stdin > /tmp/ready-out.txt 2>&1; then
    fail "empty stdin must exit 1"
fi
grep -qF "no input on stdin" /tmp/ready-out.txt || fail "empty stdin must say so"
echo "OK: empty stdin exits 1"

if run_ready tests/fixtures/invalid-two-lines.txt > /tmp/ready-out.txt 2>&1; then
    fail "two-line file must exit 1"
fi
grep -qF "got 2 lines" /tmp/ready-out.txt || fail "two-line file must say so"
echo "OK: multi-line file exits 1"

OUT="$(run_ready --help)"
echo "$OUT" | grep -qF "usage: ready" || fail "--help must print usage"
echo "OK: --help exits 0"

if run_ready --bogus > /tmp/ready-out.txt 2>&1; then
    fail "unknown option must exit 1"
fi
grep -qF "unknown option" /tmp/ready-out.txt || fail "unknown option must say so"
echo "OK: unknown option exits 1"

if run_ready a b > /tmp/ready-out.txt 2>&1; then
    fail "too many arguments must exit 1"
fi
echo "OK: too many arguments exits 1"

echo ""
echo "=== 4. crush-pkg check ==="
(cd "$ROOT" && "$CRUSH_PKG" check)

echo ""
echo "ALL READY CHECKS PASSED."
