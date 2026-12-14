- **`target(score)` climbs toward a failure at the far end of what you can measure.** Inside a
  check, `target(total)`, or `target(count, "items")` for one of several labels, scores the try;
  from a quarter of the way in, each try starts from a label's best, joined to another good one
  or with a few choices changed, and a change that helped goes further (decisions 62 and 177). The
  steps come from Java's own stream, so a seed climbs as it does in Java and Rust. A pass's event
  records each label's best in `targets`.
