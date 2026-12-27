- **A crash under `.exhaustively()` replays the value that crashed.** The next run looked for the
  crash among random tries, so it replayed another value, or found no crash at all. A try that no
  seed draws is now kept by its own choices.
