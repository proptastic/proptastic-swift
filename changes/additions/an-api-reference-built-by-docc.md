- **An API reference, built by DocC.** Each library product has a reference built from its doc
  comments, `Proptastic`'s opening on a page in the README's shape, and `.spi.yml` tells the Swift
  Package Index to build and host it for each release once the package is listed there. CI's
  `reference` job builds every product's with warnings as errors, so a link in a doc comment that
  doesn't resolve fails a pull request, and `just reference` builds it locally.
