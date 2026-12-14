import Foundation
import Testing

@testable import Proptastic

#if canImport(Glibc)
  import Glibc
#elseif canImport(Darwin)
  import Darwin
#endif

@Suite struct BusyTests {
  @Test func aProgramIsBusyWhenTheSystemSaysSoItselfOrBeneathAnotherError() {
    let textBusy = NSError(domain: NSPOSIXErrorDomain, code: Int(ETXTBSY))
    #expect(busy(textBusy))
    let wrapped = NSError(
      domain: NSCocoaErrorDomain, code: 256, userInfo: [NSUnderlyingErrorKey: textBusy])
    #expect(busy(wrapped))
    #expect(!busy(NSError(domain: NSPOSIXErrorDomain, code: Int(ENOENT))))
    #expect(!busy(NSError(domain: NSCocoaErrorDomain, code: Int(ETXTBSY))))
    #expect(!busy(NSError(domain: NSCocoaErrorDomain, code: 256)))
  }
}
