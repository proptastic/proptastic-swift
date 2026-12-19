# ``ProptasticIdentifiers``

Identifiers with a check digit, valid or a character off, for both sides of a validator.

## Overview

Each domain draws an identifier's body, then computes its check, so every value passes its check
and so does every value a failure shrinks to. ``Identifiers/mistyped()`` changes one character to
another of its kind that the check catches, which is what a validator must refuse. Import this
module beside `Proptastic` in a test target that depends on the `ProptasticIdentifiers` product.

## Topics

### Identifiers

- ``luhnNumbers()``
- ``ibans()``
- ``isins()``
- ``isbns()``
- ``Identifiers``
