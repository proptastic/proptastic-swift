- **A model that has ended never keeps its property waiting, and one that won't end is killed.**
  Closing a model waited on Foundation to hear that its process had ended, and with dispatch
  short of threads, as under several test runs at once on a Mac, it never did: two runs waited
  an hour on models that had already gone. proptastic now looks for the model's end itself, every
  5 ms, leaving the process for Foundation to reap. A model still running 10 seconds after it's
  stopped is killed, with what it started, and the run says so on stderr:
  `proptastic: the model <command> didn't end within 10 seconds of being stopped, so it was killed`.
