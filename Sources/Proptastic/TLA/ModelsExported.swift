// `Models.check()`, called from a test, and `Models.build()` are `ProptasticModels`', which a test
// reaches through this library as it always has; an executable that runs `build()` depends on
// `ProptasticModels` alone, as it can't load Testing or XCTest on macOS.
@_exported import ProptasticModels
