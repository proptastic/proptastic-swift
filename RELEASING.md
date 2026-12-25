# Releasing proptastic-swift

A Swift package is released by its tag: SwiftPM resolves `from: "X.Y.Z"` to the tag `vX.Y.Z`, so
there's nothing to upload. A release is the tag, on a commit whose `CHANGELOG.md` has the
release's section, and a GitHub release whose notes are written for it
([Release notes](#release-notes)). Tags and releases are
Brian's call ([AGENTS.md](AGENTS.md)).

The version is the train's, the same as the Java and Rust editions' where they release together:
1.2.0 was the Swift edition's first, numbered as the train whose features it shipped.

## Before a release

`just release-check X.Y.Z` says whether X.Y.Z is ready, or lists what isn't:

- **The changelog:** X.Y.Z has entries waiting in `changes/`, or its section in `CHANGELOG.md`
  (`scripts/changelog.sh check --for X.Y.Z`).
- **The release notes:** `release-notes/X.Y.Z.md` is there and keeps its rules, and once
  `CHANGELOG.md` has X.Y.Z's section, `scripts/changelog.sh notes X.Y.Z` prints them.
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
   and deletes them ([changes/README.md](changes/README.md)); the release notes,
   `release-notes/X.Y.Z.md`, written from that section ([Release notes](#release-notes)); and, for
   a new X.Y, the `from: "X.Y.0"` a reader copies, in `README.md`, `Proptastic.docc/Proptastic.md`
   and `docs/quickstart/Package.swift`, then `just docs-output`, which writes `docs/swift.json`
   again. Its description says what `just release-check X.Y.Z` printed.
2. **The tag,** once the pull request is merged and its commit is green, on the squash commit. Neither
   a pull request nor a push to main runs a job on a Mac, so first run them all by hand, and check the run is of the
   release commit and green:
   ```sh
   gh workflow run ci.yml --ref main
   gh run list --workflow ci.yml --event workflow_dispatch --limit 1 \
     --json headSha,status,conclusion,url
   git tag vX.Y.Z <release commit> && git push origin vX.Y.Z
   ```
3. **The GitHub release,** titled `vX.Y.Z`, its notes `release-notes/X.Y.Z.md` and a link to
   the changelog's section; `notes` fails, and nothing is created, without them:
   ```sh
   sh scripts/changelog.sh notes X.Y.Z > notes.md &&
     gh release create vX.Y.Z --title vX.Y.Z --notes-file notes.md
   ```
4. **The docs site,** in a proptastic pull request: `scripts/pin-swift.sh` there pins the site's
   Swift snippets and captures again and moves its `released.json` to X.Y.Z
   (`scripts/released.mjs`), so the `<NewIn>` badges for what X.Y.Z brings show nothing.

## Release notes

The changelog is the complete record: every change, said plainly and exactly. The release notes are
what a developer reads on the release's page: the few changes they'll feel, said warmly. So they're
written for each release, as `release-notes/X.Y.Z.md` in the release commit, and the release
publishes that file, never the changelog's section. `scripts/changelog.sh notes X.Y.Z` prints them,
with a link to the changelog's section after, and fails when the file is missing, has no item, or
names a pull request, an issue or a decision by number; `scripts/changelog.sh check` holds every
file in `release-notes/` to the same.

Write them from the changelog's section (`scripts/changelog.sh preview X.Y.Z`), for someone who
uses proptastic and has never seen this repository:

- **Benefit first, for something new.** Say what the reader can now do, not how it works, and vary
  the voice: "Now you can …", "Meet …", "Your failing test now …".
- **Before and after, for a fix.** "Previously …; now …".
- **Only shipped bugs.** A fix is in the notes only if its bug was in a release someone could
  install. A bug made and fixed between two releases gets no line, so compare with the release
  before this one, not with `main` last week.
- **Curated, not complete.** The changes a reader will feel, the most felt first; the changelog has
  the rest. Leave out what only someone working on proptastic sees.
- **Plain words.** No file names, issue or pull request numbers, decision numbers, contract ids or
  card names. Name a type, setting or command where the reader needs it to use the change.
- **Warm and short.** Each item is a bold headline of a few words, then one or two sentences. An
  optional sentence above the items can say what the release is about.

The same change, in both registers:

Changelog, `changes/fixes/builds-under-xcodebuild.md`:

```markdown
- **A package that depends on proptastic builds under `xcodebuild`.** Xcode builds a dependency
  with `-suppress-warnings`, which proptastic's warnings-as-errors setting conflicted with, so
  `xcodebuild test` stopped before compiling a test. The setting now holds only in proptastic's
  own builds.
```

Release notes, `release-notes/X.Y.Z.md`:

```markdown
- **Builds under Xcode.** Previously `xcodebuild test` stopped before compiling a single test in a
  package that depends on proptastic; now it builds and runs your properties.
```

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
