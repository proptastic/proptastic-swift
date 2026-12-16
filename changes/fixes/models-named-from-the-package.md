- **`Models.build()` and `Models.check()` name each file from the package's root.** They printed
  a spec's whole path, `/…/models/tla/BigCounter.tla has more than 10,000 states…`, where Java
  prints `models/tla/BigCounter.tla`. Every file they name is now named from the root of the
  package the models are in, and by its whole path only when it's outside it.
