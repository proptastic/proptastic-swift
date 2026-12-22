- **A finite `Double` or `Float` prints as Java prints it.** A counterexample, `fails for any` and
  an event's text wrote Swift's own `description`, `1e-05`, `0.0001` and `10000000.0`, where every
  other edition writes `1.0E-5`, `1.0E-4` and `1.0E7`, and the least double as `5e-324`, not
  `4.9E-324`. They now write what JDK 19 and later's `Double.toString` and `Float.toString`
  specify (decision 195). The pin line keeps Swift's literals, and a seed draws what it drew.
