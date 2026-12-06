# ready

Parse a READY line into JSON. Used by `vstar report` and `vstar gate`.

## Usage

```sh
ready "READY nixpt/crush-ast#678 abc1234def5678 gates: lint, tests"
# {"repo":"nixpt/crush-ast","pr":678,"sha":"abc1234def5678","gates":["lint","tests"],"caveats":[]}

ready line.txt            # parse the READY line in a file
echo "READY ..." | ready  # parse a line from stdin (also: ready -)
ready --check "READY ..." # validate: prints `ok` (exit 0) or the fault (exit 1)
ready --help              # usage
```

## Examples

```sh
ready "READY nixpt/crush-ast#678 abc1234def5678 gates: lint, tests"
# {"repo":"nixpt/crush-ast","pr":678,"sha":"abc1234def5678","gates":["lint","tests"],"caveats":[]}

ready "READY nixpt/pheobe#30 dca8628ba1c22cedab9b650bd518cfe919f8d1e1 gates: unit, clippy, fmt caveats: flaky-net, needs-rebase"
# {"repo":"nixpt/pheobe","pr":30,"sha":"dca8628ba1c22cedab9b650bd518cfe919f8d1e1","gates":["unit","clippy","fmt"],"caveats":["flaky-net","needs-rebase"]}

ready --check "READY nixpt/crush-ast#abc abc1234 gates: lint"
# ready: error: pr must be an integer (got 'abc')   (exit 1)
```

## Grammar

```
READY <owner>/<name>#<pr> <sha> gates: <g1>, <g2> [, ...] [caveats: <c1>, ...]
```

- `READY` is the literal keyword, uppercase.
- repo is `owner/name`; each side is letters, digits, `_`, `-`, `.`.
- pr is a positive integer (at most 10 digits).
- sha is 7–40 hex characters (full or abbreviated).
- `gates:` is a comma-separated list of gate names (letters, digits, `_`, `-`).
- `caveats:` is an optional trailing comma-separated list of the same shape.
- Whitespace around tokens is flexible; a comma may appear before `caveats:`.
- Output is compact JSON on one line with keys `repo`, `pr`, `sha`, `gates`, `caveats` (`caveats` is `[]` when absent). `--check` prints `ok` instead.

## Assumptions (for nix to correct)

These are pinned from the spec sheet, not from a reference corpus — if the
real READY lines differ, the grammar needs updating:

1. Gates are a comma-separated list after `gates:`.
2. Caveats are an optional trailing `caveats:` section, also comma-separated.
3. Repo is `owner/name`; pr is an integer; sha is a hex string (full or abbreviated).
4. A gate may not be named `caveats` when followed by `:` — `caveats:` is
   always the section marker there. A bare gate named `caveats` (no colon)
   is still a gate.
5. One line only: a file must contain exactly one non-empty READY line.

## Limits

- No multi-line input: one READY line per invocation.
- stdin reads one line (`io.read_line`); a second line on stdin is ignored.
- Errors print to stdout (0.13.0 has no stderr print); the non-zero exit
  code is what marks a failure.
- Built on the `lexer` (char cursor) and `text` capsule libraries.

## Tests

```sh
./run-tests.sh   # caps audit, crush-test suite, CLI fixture tests, crush-pkg check
```
