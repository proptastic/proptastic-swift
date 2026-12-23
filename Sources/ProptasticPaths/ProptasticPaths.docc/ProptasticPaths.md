# ``ProptasticPaths``

Path text with the names that broke real tools.

## Overview

``paths()`` draws one to five names joined by a separator, one in four a hostile one: `..`, `.git`
in another case, a Windows device name, a trailing dot or space, a name past 255 characters, NFC
and NFD forms. ``PathProfile`` says whose rules apply. Import this module beside `Proptastic` in a
test target that depends on the `ProptasticPaths` product.

Provisional: which system's rules count is contested, so a minor release may change what's drawn.

## Topics

### Paths

- ``paths()``
- ``paths(_:)``
- ``PathProfile``
- ``Paths``
