- **A pin line builds an optional holding nil.** A failing input with an optional that held an
  optional's nil, an `Int??` of `.some(nil)`, was pinned as `Optional(nil)`, which Swift builds as
  `nil`, so the pinned run tried another input. It's written `.some(nil)` now, as is any optional
  holding an optional.
