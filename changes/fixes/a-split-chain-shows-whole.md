- **A chain split over lines shows from its start.** A failure under XCTest in a helper method
  called at the end of a chain split over lines showed only that call on its line,
  `↳ .located()`. It now shows the chain from its receiver,
  `↳ fee.map { fee in fee + 1 }.located()`.
