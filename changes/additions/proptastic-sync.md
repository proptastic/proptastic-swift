- **`ProptasticSync`: switch points inside the code under test.** A product the code under test
  imports in place of `Synchronization` under `#if PROPTASTIC` (`swift test -Xswiftc
  -DPROPTASTIC`), as Rust's `cfg(proptastic)` swaps `std::sync`: its `Mutex`, `Atomic` and a lock
  that reads as `OSAllocatedUnfairLock` behave as the originals anywhere but on a schedule of
  steps on threads, where each is a point before what it does, named by where it's called,
  `paused before it stores at Bank/Counter.swift:12`, and a lock by where it was made, `Mutex
  made at Bank/Account.swift:9`. It re-exports `Synchronization`, so it stands for it whole. Its
  own code never counts as the code under test's in coverage-guided search.
