# Contributing to proptastic-swift

[AGENTS.md](AGENTS.md) holds the conventions the code is held to, and `just --list` the commands.
Run `just check` before a pull request.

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
