- **`just rerun-xcode` builds its fixture's proptastic as a user's Xcode would.** The justfile's
  `PROPTASTIC_STRICT` reached xcodebuild, which then built proptastic as a dependency with
  `-warnings-as-errors` and stopped on Xcode's own `-suppress-warnings`.
