- **`elements`, `oneOf`, `weighted`, `.map`, `.filter`, `.flatMap` and `domain(…)`.** Pick one of
  some values, `elements("buy", "sell")`, or of some domains, `oneOf(deposits, withdrawals)`, each
  as likely unless `weighted(3, …)`; pass values through `.map`, keep some with `.filter`, or let
  one value pick the next domain with `.flatMap`. Build your own with `domain { source in … }`,
  or from others with `domain(symbols, quantities, into: Trade.init)`. A filter that finds nothing
  in 100 draws discards the try, and giving up names it: `a filter rejected 100% of them`.
