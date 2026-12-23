- **Bytes as text: `bytes().inBase64()` and `.inHex()`.** Each text is the encoding of the bytes
  drawn, so a counterexample shrinks to the shortest bytes and stays valid. `.urlSafe()` and
  `.unpadded()` write base64 as URLs and JSON Web Tokens do, and `.nonCanonical()` draws what a
  strict decoder must refuse: stray pad bits, wrong padding, a digit too many.
