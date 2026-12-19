# ``ProptasticMacros``

Macros that draw your types and write your steps.

## Overview

``Arbitrary()`` makes a struct or an enum one `any(_:)` draws, field by field or case by case.
``StepBuilder()`` writes typed steps and typed pins from a protocol of steps, and ``Handle(_:on:)``
says which of its methods keep or draw handles. They're a product of their own, so only a package
that uses one builds swift-syntax. This module re-exports `Proptastic`.

## Topics

### Drawing your types

- ``Arbitrary()``

### Writing steps

- ``StepBuilder()``
- ``Handle(_:on:)``
