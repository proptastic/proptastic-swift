// The one function run as the library loads, before `main` and so before any test starts. Swift
// has no such hook, and XCTest tells an observer only of the cases that start after it's
// registered, so one registered by a property's first check would miss the test that check is in.

#include "ProptasticLoad.h"

__attribute__((constructor)) static void proptastic_load(void) { proptastic_observe_xctest(); }
