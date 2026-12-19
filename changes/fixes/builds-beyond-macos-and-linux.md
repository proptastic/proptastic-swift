- **proptastic builds for iOS, tvOS, watchOS, visionOS and Android.** 1.2.1 declared iOS 18 but
  built only for macOS and Linux, as starting TLC needs Foundation's `Process`, which no other
  system has. Starting TLC, Lake, a model's program or a crash replay's child is now built only on
  macOS and Linux; elsewhere each says plainly that it can't, and the rest of the library is the
  same. tvOS 18, watchOS 11 and visionOS 2 are declared beside macOS 15 and iOS 18. WebAssembly
  isn't supported.
