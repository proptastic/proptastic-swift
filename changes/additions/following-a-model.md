- **Following a model: `.follows(model) { … }`, `lean(…)` and `command(…)`.** In place of
  `.check`, each try's values go to a model, a process of its own speaking JSON lines, and the
  code's answer must be the one it gives, compared as JSON: `model LeapYear said false, code said
  true (outcome common)`, shrunk as any failure. `command("python3", "models/desk.py")` runs any
  executable from the package's root; `lean("TradingDesk")` the program Lake built in
  `models/lean`, `trading-desk`, or `lean(project, executable)`, with `PROPTASTIC_MODELS` moving
  the directory, and fails, naming how to build it, when it isn't built. A pass prints `followed
  model LeapYear 1.2.0 on 100 tries (command; proved leap_iff) · outcomes leap 26 · common 74`
  and how sure it is, and fails when an outcome never came up, unless `.unreachable(outcome,
  reason)` says why it can't, which fails in turn if it does.
