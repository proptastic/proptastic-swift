- **A failure shows the name a test is shown by.** A Swift Testing test with a display name,
  `@Test("sorting keeps every element")`, has it after its own name in the header, quoted and
  escaped as a Swift string: `keepsSizeNamed() ("sorting keeps every element") failed after 3
  tries (seed 0x5eed)`, and so does every other line that names the test. The manifest and the
  events carry it as `displayName`, a field added within v1, for `proptastic explain` and the
  reports. XCTest gives a test none. What a seed draws, the property's id and its saved files are
  unchanged (decision 180).
