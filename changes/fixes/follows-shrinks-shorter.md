- **A `.follows` failure shrinks to a shorter input.** Its message prints both answers, and a
  shorter input gives shorter answers, so shrinking took every shorter input that failed for
  another failure and kept the longer one: a counter's model stopped at 5 or 15 increments where
  Java shrinks to 4. An answer the model doesn't give is now the same failure whatever the answers
  say, as in Java, so it shrinks to the shortest input that fails.
