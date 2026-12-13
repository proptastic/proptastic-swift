- **A trap on arm64 macOS reaches Swift's backtracer as the fault it was.** There a `brk`, Swift's
  trap, arrives as `SIGTRAP` with the code a raised signal has, so proptastic raised it again and
  the crash report showed a raise. The instruction the thread stopped at now tells them apart. And
  a signal a test sends its own process, as `raise` and `abort` do from a worker thread on Darwin,
  is put down to the try armed last, so its property is named and replayed.
