# ``ProptasticSync``

The standard library's locks and atomics, as steps on threads see them.

## Overview

Code under test imports this module in place of `Synchronization` under `#if PROPTASTIC`, so a
schedule sees each lock taken and each atomic touched, and can switch threads there. Anywhere but
on a schedule, each reads and works as the one it stands for. Depend on the `ProptasticSync` product
from the code under test, not only from its tests.

## Topics

### Locks

- ``Mutex``
- ``OSAllocatedUnfairLock``

### Atomics

- ``Atomic``
