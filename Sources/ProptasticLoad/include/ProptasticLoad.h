// What runs as proptastic loads: see Load.c.

#ifndef PROPTASTIC_LOAD_H
#define PROPTASTIC_LOAD_H

/// Registers proptastic's XCTest observer, where there's XCTest: Swift's, in
/// Sources/Proptastic/XCTest/CaseObserver.swift.
void proptastic_observe_xctest(void);

#endif
