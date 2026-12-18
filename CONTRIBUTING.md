# Contributing to proptastic-swift

This page is how the work on proptastic-swift is done, so that it reads the same as in proptastic
and proptastic-rs. [AGENTS.md](AGENTS.md) holds the conventions the code is held to, and
`just --list` the commands.

## Reporting a bug or asking for something

Open an [issue](https://github.com/proptastic/proptastic-swift/issues/new/choose). For a bug, the
form asks for what helps most: proptastic's version, your Swift, how you ran the property
(`swift test`, Xcode or the `proptastic` command), under Swift Testing or XCTest, and what it
printed. The failure's seed, and a small package that shows the problem, are best of all.

For a security problem, don't open an issue: see [SECURITY.md](SECURITY.md).

Everyone taking part in issues, pull requests and discussions agrees to the
[Code of Conduct](CODE_OF_CONDUCT.md). To report a breach of it, see its
[Enforcement](CODE_OF_CONDUCT.md#enforcement) section.

## Setting up

You need Swift 6.2 or later, on macOS 15 or later or on Linux, and [just](https://just.systems)
1.59.0 or later. On Linux without a toolchain, use the image CI runs in:
`docker run --rm -v "$PWD":/w -w /w swift:6.2-noble swift test`.

```sh
git clone https://github.com/proptastic/proptastic-swift.git
cd proptastic-swift
just setup
just check
```

`just setup` turns on the commit message hook, once per clone. `just check` runs everything a pull
request needs to pass: the format, every lint as an error, the contract's pin, the tests and the
docs' Swift.

## Warnings are errors, under `just`

`just` exports `PROPTASTIC_STRICT=1`, and Package.swift turns every warning into an error where
it's set. CI's `check` jobs run `just ci`, so a warning fails them.

A plain `swift build` or `swift test` doesn't set it, so a warning there passes and fails CI later.
Run `just`, or set the variable yourself, before you push:

```sh
PROPTASTIC_STRICT=1 swift test
```

It's for proptastic's own build only. It must never reach the build of a package that depends on
proptastic: Xcode builds a dependency with `-suppress-warnings`, and stops on it beside
`-warnings-as-errors`, so the dependant's build fails on proptastic's settings rather than its own
code. That's why `scripts/rerun-xcode-check.sh`, which builds a fixture that depends on proptastic,
unsets it first.

## Making a change

- **Follow [AGENTS.md](AGENTS.md):** the conventions the code is held to, and why.
- **Tests:** a change in behaviour comes with a test that fails without it. Coverage is held at
  its floor (`just coverage`), and mutastic runs on each pull request's changed lines.
- **The docs:** a change to what the docs site shows changes the `docs/` package's snippets and
  captures with it (`just docs-output`), so a page never shows Swift that doesn't build and run.
- **The changelog:** a change someone using proptastic would notice gets an entry, as a file of
  its own in `changes/<section>/` ([changes/README.md](changes/README.md)). Don't edit
  `CHANGELOG.md`: a release gathers the files into it ([RELEASING.md](RELEASING.md)).
- **The contract:** a public name, a setting or what a failure prints is proptastic's contract,
  pinned in `contract/`. A change to it starts in proptastic/proptastic, and the pin moves with
  `just pin-contract`.

## Pull requests

- One change per pull request, with a description of what it changes and why. The template asks.
- CI must pass.

## Commit messages

[Conventional Commits](https://www.conventionalcommits.org) and 42/72:

- **Subject:** `type(scope): subject`, at most 42 characters, imperative ("add", not "adds" or
  "added") and lower case, no full stop at the end.
- **Type:** `feat`, `fix`, `docs`, `test`, `refactor`, `perf`, `build`, `ci`, `chore` or `revert`.
  A breaking change adds `!` before the colon, or a `BREAKING CHANGE:` footer.
- **Scope:** optional and lower case, the area: `core`, `domains`, `models`, `contract`, `docs`,
  `ci` or `release`. Leave it out when a change spans several.
- **Body:** after a blank line, wrapped at 72, saying why: what was wrong or missing, and what the
  change does about it. URLs, indented or fenced code, and trailers such as `Co-Authored-By:`
  (last) may run longer.

`.githooks/commit-msg` checks each message as you commit. CI runs the same check on each new
commit (`.githooks/check-commits`); `sh .githooks/test-commit-msg` tests the hook.

A pull request is squash-merged, and its title and " (#<number>)" become the subject on `main`:
keep the title to 42 characters, and the whole subject fits 50. CI checks it
(`.githooks/check-title`), again whenever the title is edited.

Merge with `just merge` (`.githooks/merge-pr`), not `gh pr merge` by hand. It writes the subject
from the title, takes the body from a file (wrapped at 72) or leaves it empty, checks the whole
message with `commit-msg`, and merges once every check has passed: through the merge queue when
`main` has one, straight away otherwise.

```sh
just merge 12                   # subject "<title> (#12)", no body
just merge 12 body.txt          # with a body that says why
```

## Licence

proptastic is under the [Apache License 2.0](LICENSE). Contributions are accepted under the same
licence: by opening a pull request, you agree yours is offered under it.
