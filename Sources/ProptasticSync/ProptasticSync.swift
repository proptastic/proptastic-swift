// ProptasticSync: the standard library's synchronisation, seen by steps on threads (decisions 39
// and 65, E22). `Mutex`, `Atomic` and an `OSAllocatedUnfairLock`-shaped lock read and behave as
// theirs anywhere but where proptastic runs steps on threads. There, each is a point where another
// thread may go on, a thread asking for a lock another holds waits while another runs, and a
// deadlock is found and named.
//
// Swift has no agent to rewrite the code under test, so the code takes these in place of the
// standard library's by a compilation condition, as Rust's `cfg(proptastic)` swaps `std::sync`.
// Where it says `import Synchronization`, it says
//
//     #if PROPTASTIC
//       import ProptasticSync
//     #else
//       import Synchronization
//     #endif
//
// and the same in place of `import os` for `OSAllocatedUnfairLock`; the condition is on only for
// a build that asks for it, `swift test -Xswiftc -DPROPTASTIC`, and the target depends on the
// `ProptasticSync` product, which has no test framework in it. It re-exports `Synchronization`,
// whose `Mutex` and `Atomic` its own shadow, so it stands for `Synchronization` whole: the
// orderings, `AtomicRepresentable` and the rest are the standard library's own.
//
// Without the condition, steps on threads still switch before each step and each lock taken from
// `lock(name)`, as that's proptastic's own; with it, inside the code too. A type can't name the
// field it guards, so a point is named by where it's called, `paused before it loads at
// Bank/Counter.swift:12`, and a lock by where it was made, `Mutex made at Bank/Account.swift:9`,
// or by the name given to `lock(name)`. What has no stand-in here, Foundation's `NSLock`, a
// `DispatchSemaphore`, a sleep, an actor, isn't seen: a thread blocked in one is said not to come
// back.
@_exported import Synchronization
