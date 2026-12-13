- **A string shrinks to everyday characters.** A counterexample with fewer characters past
  printable ASCII is simpler, before it has fewer choices (decision 43), so a failure on a string's
  length shrinks to `"aaaa"`, never `"aa😀😀"`. A string records its characters' spans, so the
  shrinker deletes and sorts whole characters: the contract's shrink traces that draw strings are
  held too.
