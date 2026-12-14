- **A model whose program is busy is started once it's free.** For an instant after another
  thread starts a process, that process holds a copy of every descriptor this one has open, so a
  model proptastic had just written or built could fail to start as `Text file busy`. A model's
  start is now tried again, 20 ms apart, up to 10 times, while its program is busy.
