# The build's verbs, one word each, the same as proptastic-rs's and mutastic-swift's where they
# have them: `just` lists them. A recipe is one line over swift or a script, so the words outlive
# the tools beneath. They need `swift` on the PATH, 6.2 or later: on Linux without one, the
# swift:6.2-noble image CI runs in.

set minimum-version := "1.59.0"
set default-list
# A recipe's arguments reach its commands as "$@", each as it was typed: a glob or a space in one
# isn't split or expanded again.
set positional-arguments
# Every warning fails proptastic's own builds (AGENTS.md's rule 1); Package.swift reads it, so a
# package that depends on proptastic never inherits it (Xcode suppresses a dependency's warnings).
export PROPTASTIC_STRICT := "1"

# Turns on the commit message hook
[group('setup')]
setup:
    git config core.hooksPath .githooks
    # git blame reads .git-blame-ignore-revs only when told to, and fails when
    # the file is named but missing; set it where the file exists.
    if [ -f .git-blame-ignore-revs ]; then git config blame.ignoreRevsFile .git-blame-ignore-revs; fi

# Says what this repository is, how to try it and where things are
[group('setup')]
start-here:
    @cat .github/start-here.txt

# Times the library's run of a property, scenario by scenario, or those the arguments pick, in a
# debug build as swift test makes: just bench list --slow, or just bench --release
[group('run')]
bench *args:
    sh scripts/bench.sh "$@"

# Compiles the library and its tests
[group('build')]
build:
    swift build --build-tests

# Formats the code
[group('check')]
fmt:
    swift format format --in-place --recursive Package.swift Sources Tests docs/Package.swift docs/Sources docs/Tests docs/Plugins docs/quickstart bench/Package.swift bench/Tests

# Checks the format and every lint, as errors, without the tests
[group('check')]
lint:
    swift format lint --strict --recursive Package.swift Sources Tests docs/Package.swift docs/Sources docs/Tests docs/Plugins docs/quickstart bench/Package.swift bench/Tests
    "$(sh scripts/swiftlint.sh .build/tools)" lint --quiet

# Runs the tests, or those the arguments pick: just test --filter SeedTests
[group('check')]
test *args:
    swift test "$@"

# Everything a pull request needs to pass: the format, the lints, the contract's pin, the tests
# and the docs' code
[group('check')]
check: lint contract test docs

# Runs the tests measured, and fails below the coverage floor: set where the code was, then held
[group('check')]
coverage:
    sh scripts/coverage.sh 100

# Builds the API reference, each library product's, with DocC, as the Swift Package Index does,
# every warning an error, and checks its pages cite no decision by number: CI's `reference` job
[group('check')]
reference:
    swift package generate-documentation --warnings-as-errors --target Proptastic --target ProptasticMacros --target ProptasticSync --target ProptasticModels --target ProptasticIdentifiers --target ProptasticSerials --target ProptasticPaths --target ProptasticInternet
    sh scripts/reference-check.sh

# Runs the probes' tests in a build with sanitizer coverage, which a plain build can't check
[group('check')]
probes:
    sh scripts/probes.sh

# What CI runs on every pull request: the checks, with the tests measured, the probes, a rerun
# line run, a package's models built, and the docs' code
[group('ci')]
ci: lint contract coverage probes rerun models docs

# Runs the rerun line a failing property prints, and checks it runs that one test again
[group('ci')]
rerun:
    sh scripts/rerun-check.sh

# Builds the package and runs the macros' tests at one end of swift-syntax's range, or checks a
# package needing another swift-syntax in it resolves: just syntax lowest|highest|X.Y.Z|dependant
[group('ci')]
syntax which:
    sh scripts/syntax-check.sh "$@"

# Runs the rerun lines and a crash's replay under xcodebuild, as `rerun` does under SwiftPM: macOS
# only
[group('ci')]
rerun-xcode:
    sh scripts/rerun-xcode-check.sh

# Builds a sample package's models with `swift run Models`, and checks them with its test where
# PROPTASTIC_TEST_TLC names TLC
[group('ci')]
models:
    sh scripts/models-check.sh

# Runs the code proptastic's docs show for Swift (docs/): every snippet compiled and run, every
# capture held to what its property prints now, and docs/swift.json to both
[group('docs')]
[working-directory('docs')]
docs:
    swift test

# Writes the docs' captures again, then docs/swift.json, the snippets and captures proptastic's
# docs site pins (its scripts/pin-swift.sh), gathered last
[group('docs')]
[working-directory('docs')]
docs-output:
    PROPTASTIC_DOCS_WRITE=1 swift test --skip ExportTests
    PROPTASTIC_DOCS_WRITE=1 swift test --filter ExportTests

# Checks the contract's copy is the pinned file, and runs the contract's tests
[group('contract')]
contract:
    sh scripts/contract-pin-check.sh
    swift test --filter ContractTests

# Pins proptastic's contract at a commit or branch of proptastic, main by default
[group('contract')]
pin-contract *REF:
    sh scripts/pin-contract.sh "$@"

# Prints the next release's changelog section, as it would read
[group('merge')]
changelog-preview *args:
    sh scripts/changelog.sh preview "$@"

# Checks the changelog's entries, and that only a release edits CHANGELOG.md
[group('merge')]
changelog-check *args:
    sh scripts/changelog.sh check "$@"

# Checks what releasing X.Y.Z needs, all at once: just release-check 1.3.0
[group('merge')]
release-check VERSION:
    sh scripts/release-check.sh "$@"

# Merges a pull request once its checks pass, through the merge queue if main has one: just merge 7 body.txt
[group('merge')]
merge N *body:
    sh .githooks/merge-pr "$@"

# Checks the justfile's format, that its verbs are those .github/just-verbs.txt lists, and that
# `just start-here` names only verbs and paths that are here
[group('ci')]
[script('bash')]
justfile-check:
    set -euo pipefail
    just="{{ just_executable() }}"
    "$just" --justfile justfile --fmt --check
    if ! "$just" --justfile justfile --summary | tr ' ' '\n' | diff -u .github/just-verbs.txt -; then
      echo "The verbs aren't those .github/just-verbs.txt lists (-), but the justfile's (+)." >&2
      echo "People and agents type them: keep a verb, or say it's gone in the list and the docs." >&2
      exit 1
    fi
    sh scripts/start-here-check.sh "$just"
