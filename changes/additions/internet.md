- **`ipAddresses()`, `domains()`, `emails()` and `urls()`, in the `ProptasticInternet` product.**
  Each drawn by construction in the profile its word names (decision 94): IP addresses as their
  text, version 4 first, shrinking to `0.0.0.0`; RFC 1123 host names, shrinking to `a.com`;
  emails RFC 5322's dot-atom and HTML both accept, shrinking to `a@a.com`; and `https` and `http`
  URLs a WHATWG parser leaves as they are, shrinking to `https://a.com/`. `domains(_:)`,
  `emails(_:)` and `urls(_:)` take the test's own top-level domains or hosts. Provisional.
