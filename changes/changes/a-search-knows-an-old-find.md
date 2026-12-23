- **A search says when the failure it met isn't new.** `proptastic fuzz` adds what it finds to the
  corpus, and the next night's search meets it again until it's fixed. The property's event now says
  `fromCorpus: true` then, a crash's too, so `fuzz` reports a bug you know about as one, and exits
  1 only for a new one (decision 199).
