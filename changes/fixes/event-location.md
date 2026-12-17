- **A failure's event says where the check failed.** Its `location` was always `null`. It's now
  the file, as the manifest's `at` names one (`BankTests/BankTests.swift`), and the line of the
  issue that failed the try, as Java's and Rust's events say it; `null` still where that isn't
  known, as for an error thrown.
