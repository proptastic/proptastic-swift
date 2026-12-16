- **A child replaying a crash that has ended is never taken for a stuck one.** The child's end was
  waited on through Foundation, which may hear of it late: on Linux, not until every process the
  child left behind has let go, so a child that had trapped could be stopped at its two-minute
  limit and the crash left unshrunk. proptastic now looks for the child's end itself, every 5 ms,
  and takes how it ended, a signal or an exit, from the system, leaving the process for
  Foundation to reap.
