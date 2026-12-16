#!/bin/sh
# Builds a package's models as the docs say (E31): `swift run Models` in Fixtures/Models, whose
# executable depends on ProptasticModels alone, so it starts on macOS, where an executable can't
# load Testing or XCTest. Without TLC it must exit 1, saying to set PROPTASTIC_TLC, and not trap.
# With TLC, PROPTASTIC_TEST_TLC, as CI gives it, it must write models/tla/Counter.dot as the
# fixture's graph, its test, `Models.check()`, must pass, and fail, naming the file, once the graph
# is changed.
#
#   sh scripts/models-check.sh
#   PROPTASTIC_TEST_TLC=/path/to/tla2tools.jar sh scripts/models-check.sh
set -eu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ln -s "$(pwd)" "$work/proptastic"
cp -R Fixtures/Models "$work/models"
sample=$work/models
mkdir -p "$sample/models/tla"
cp Fixtures/models/tla/Counter.tla Fixtures/models/tla/Counter.cfg "$sample/models/tla/"
out=$work/out.txt
unset PROPTASTIC_TLC PROPTASTIC_MODELS
if [ -z "${PROPTASTIC_TEST_TLC:-}" ]; then
  (cd "$sample" && swift build --product Models > "$out" 2>&1) || { cat "$out" >&2; exit 1; }
  status=0
  (cd "$sample" && swift run --skip-build Models > "$out" 2>&1) || status=$?
  if [ "$status" -ne 1 ] || grep -qE "Fatal error|Illegal instruction|core dumped" "$out" \
    || ! grep -q "proptastic: set PROPTASTIC_TLC to TLC's tla2tools.jar, to check models/tla/Counter.tla$" "$out"; then
    echo "swift run Models with no TLC exited $status, not 1, saying only to set PROPTASTIC_TLC:" >&2
    cat "$out" >&2
    exit 1
  fi
  echo "swift run Models exited 1, saying to set PROPTASTIC_TLC"
  exit 0
fi
export PROPTASTIC_TLC="$PROPTASTIC_TEST_TLC"
dot=$sample/models/tla/Counter.dot
if ! (cd "$sample" && swift run Models > "$out" 2>&1) || ! grep -q "proptastic: wrote .*Counter.dot" "$out"; then
  echo "swift run Models didn't write the graph:" >&2
  cat "$out" >&2
  exit 1
fi
if [ "$(sort "$dot")" != "$(sort Fixtures/models/tla/Counter.dot)" ]; then
  echo "swift run Models wrote a graph that isn't the fixture's" >&2
  exit 1
fi
if ! (cd "$sample" && swift test > "$out" 2>&1); then
  echo "Models.check() failed on the graph Models.build() wrote:" >&2
  cat "$out" >&2
  exit 1
fi
echo "stale" >> "$dot"
if (cd "$sample" && swift test > "$out" 2>&1) || ! grep -q "Counter.dot isn't the graph TLC dumps" "$out"; then
  echo "Models.check() didn't fail on a stale graph, naming it:" >&2
  cat "$out" >&2
  exit 1
fi
echo "swift run Models wrote the fixture's graph, and Models.check() held it to TLC's"
