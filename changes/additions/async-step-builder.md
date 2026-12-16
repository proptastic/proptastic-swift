- **`@StepBuilder` takes `async` methods.** It refused them, saying a step can't be async, though
  `.step` takes a closure that awaits and steps that await run one at a time and on threads; so a
  failure of such steps pinned them by name with the note `// typed pins come from @StepBuilder`,
  advice that couldn't be followed. An `async` requirement is now a step that awaits, its typed
  method and pin function as any other's, as Rust's `#[step_builder]` takes an `async fn`.
