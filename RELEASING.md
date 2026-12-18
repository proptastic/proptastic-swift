# Releasing proptastic-swift

A Swift package is released by its tag: SwiftPM resolves `from: "X.Y.Z"` to the tag `vX.Y.Z`, so
there's nothing to upload. A release is the tag, on a commit whose `CHANGELOG.md` has the
release's section, and a GitHub release whose notes are that section. Tags and releases are
Brian's call ([AGENTS.md](AGENTS.md)).

The version is the train's, the same as the Java and Rust editions' where they release together:
1.2.0 was the Swift edition's first, numbered as the train whose features it shipped.

## Before a release

`just release-check X.Y.Z` says whether X.Y.Z is ready, or lists what isn't:

- **The changelog:** X.Y.Z has entries waiting in `changes/`, or its section in `CHANGELOG.md`
  (`scripts/changelog.sh check --for X.Y.Z`).
- **The contract's release rule:** nothing in Swift's adoption is pending for X.Y.Z or earlier
  (`node contract/contract.mjs release swift X.Y.Z`, the script pinned beside the contract). An
  entry that is is finished first, or given a later target in proptastic's contract, in a pull
  request that says why.
- **The docs the contract asks of every edition** hold as Swift's adoption says
  (`node contract/docs-check.mjs swift`, decision 184), as CI's `docs-check` job checks on every
  pull request.
- **The docs site:** no side of it is still coming for Swift in X.Y.Z. It runs proptastic's
  `docs/scripts/check-editions.mjs --release --edition swift --version X.Y.Z` on a copy of
  proptastic's main, the site a reader of X.Y.Z reads. A side whose card the contract plans for a
  later release is listed, not counted.

It needs node, git with the tags, curl and tar, and writes nothing tracked.

## Each release

1. **The release commit,** `chore(release): version X.Y.Z`, in a pull request: the changelog's
   section for it, `scripts/changelog.sh release X.Y.Z`, which gathers the entries in `changes/`
   and deletes them ([changes/README.md](changes/README.md)). Its description says what
   `just release-check X.Y.Z` printed.
2. **The tag,** once the pull request is merged and its commit is green, on the squash commit:
   ```sh
   git tag vX.Y.Z <release commit> && git push origin vX.Y.Z
   ```
3. **The GitHub release,** titled `vX.Y.Z`, its notes the changelog's section:
   ```sh
   gh release create vX.Y.Z --title vX.Y.Z --notes "$(sh scripts/changelog.sh notes X.Y.Z)"
   ```
4. **The docs site,** in a proptastic pull request: `scripts/pin-swift.sh` there pins the site's
   Swift snippets and captures again and moves its `released.json` to X.Y.Z
   (`scripts/released.mjs`), so the `<NewIn>` badges for what X.Y.Z brings show nothing.

## A patch from a release branch

A patch to a release main has moved past is cut from a branch made from the release's tag,
`release/X.Y.x`, as 1.2.1 was from v1.2.0:

1. The fix, in a pull request to `release/X.Y.x`, with its changelog entry; the same fix goes to
   main in a pull request of its own.
2. The release commit, `chore(release): version X.Y.Z`, on `release/X.Y.x`, then the tag and the
   GitHub release, as above.
3. **The changelog back on main,** in a pull request whose subject has the `release` scope, the
   one change to `CHANGELOG.md` a pull request may make (`scripts/changelog.sh check`): X.Y.Z's
   section exactly as the patch has it, and any entry in `changes/` that X.Y.Z already released
   deleted, or the next release lists it again. CI's `docs-check` fails main's pull requests
   until it's there (D5).
