- **A task preempted at an `await` says so in the interleaving.** On threads whose steps await,
  the shrunk steps showed where a thread paused before a lock, but nothing where a task suspended
  and another went on, so a lost update across an `await` read as two steps side by side with no
  reason. The task's column now says `paused at an await` there, as Rust's tasks say `paused at
  an .await`; a pause between two of its steps says nothing, as before.
