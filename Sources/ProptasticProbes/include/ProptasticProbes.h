// proptastic's coverage probes: the callbacks the compiler's sanitizer coverage calls from
// instrumented code, and what Swift reads of what they keep (decision 66, E22). Code built with
// `-Xfrontend -sanitize=fuzzer -Xfrontend
// -sanitize-coverage=edge,inline-8bit-counters,pc-table,trace-cmp` bumps one byte for each edge
// of its control flow and calls these functions: two before `main`, with where its counters and
// PC table are, and one for each comparison it makes. They are C functions LLVM names, so they
// are C: proptastic's one C target and its only unsafe code. This target is never instrumented
// itself (`-Xswiftc` doesn't reach C), or each comparison callback would call itself.
//
// A build without the flags calls none of them: the counters are 0, and a search runs rounds.

#ifndef PROPTASTIC_PROBES_H
#define PROPTASTIC_PROBES_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

/// The most regions of counters kept, and of the PC table: one for the test binary, and one for
/// each instrumented library it loads.
#define PROPTASTIC_REGIONS 64

/// The most comparisons kept between two takes. The code around a try makes thousands, the
/// standard library's code specialised into the test module among them (the SS3 spike), so this
/// is many times the 64 a search keeps of the code it counts.
#define PROPTASTIC_COMPARES 4096

/// Regions handed over by the instrumented code's constructors: where each starts, and how many
/// entries it has, each kept once by where it starts, as Mach-O hands one image's region over once
/// for each module (the SS3 spike on the Mac).
typedef struct {
  /// Where each region kept starts.
  uintptr_t starts[PROPTASTIC_REGIONS];
  /// How many entries each region kept has.
  size_t lengths[PROPTASTIC_REGIONS];
  /// How many regions are kept.
  size_t kept;
  /// How many times a region was handed over, kept or not.
  size_t calls;
} ProptasticRegions;

/// One comparison the instrumented code made.
typedef struct {
  /// The first side: the constant, when one side is.
  uint64_t left;
  /// The second side.
  uint64_t right;
  /// The address the comparison's callback returns to, in the function that made it.
  uintptr_t caller;
  /// Its width in bytes: 1, 2, 4 or 8.
  uint8_t width;
  /// Whether `left` is a constant in the code.
  bool constant;
} ProptasticCompare;

/// Comparisons kept while armed, the first `capacity` since the last take.
typedef struct {
  /// Where they're kept.
  ProptasticCompare *entries;
  /// How many fit.
  size_t capacity;
  /// How many were made since the last take, kept or not.
  size_t next;
  /// Whether they're kept.
  bool armed;
} ProptasticCompares;

/// Keeps the region at `start` with `length` entries, unless one at `start` is kept already or
/// `PROPTASTIC_REGIONS` are; whether it was kept.
bool proptastic_regions_keep(ProptasticRegions *regions, uintptr_t start, size_t length);

/// How many entries the regions kept have in all.
size_t proptastic_regions_total(const ProptasticRegions *regions);

/// Copies up to `capacity` bytes of the regions kept, one after another, into `into`; how many.
size_t proptastic_regions_copy(const ProptasticRegions *regions, uint8_t *into, size_t capacity);

/// Starts or stops keeping comparisons, forgetting those kept.
void proptastic_compares_arm(ProptasticCompares *compares, bool armed);

/// Keeps `compare` while armed and there's room. Off a search, a load and a branch.
void proptastic_compares_keep(ProptasticCompares *compares, ProptasticCompare compare);

/// A `switch` on `value`: `cases` is how many cases, their width in bits, then each case's value.
/// Kept as a comparison of each case, a constant, with the value.
void proptastic_compares_switch(
    ProptasticCompares *compares, uint64_t value, const uint64_t *cases, uintptr_t caller);

/// Copies up to `capacity` of the comparisons kept into `into`, in the order made, and starts
/// again; how many.
size_t proptastic_compares_take(
    ProptasticCompares *compares, ProptasticCompare *into, size_t capacity);

/// How many counters the process has: 0 when nothing in it was built with sanitizer coverage.
size_t proptastic_probes_counters(void);

/// How many times a region of counters was handed over, the same one again included.
size_t proptastic_probes_init_calls(void);

/// Copies up to `capacity` counts, every region's one after another, into `counts`; how many.
size_t proptastic_probes_snapshot(uint8_t *counts, size_t capacity);

/// Sets every counter to 0.
void proptastic_probes_reset(void);

/// How many entries the PC table has: one for each counter.
size_t proptastic_probes_pc_entries(void);

/// Copies up to `capacity` words of the PC table into `words`, two for each entry, its address
/// and its flags; how many words.
size_t proptastic_probes_pcs(uintptr_t *words, size_t capacity);

/// Starts or stops keeping the process's comparisons, forgetting those kept.
void proptastic_probes_arm_compares(bool armed);

/// Copies up to `capacity` of the process's comparisons into `into`, and starts again; how many.
size_t proptastic_probes_take_compares(ProptasticCompare *into, size_t capacity);

/// Where `__sanitizer_cov_pcs_init` is in this process: with where the symbol table says it is,
/// how far the image was moved when it was loaded.
uintptr_t proptastic_probes_anchor(void);

/// Copies the path of the image `__sanitizer_cov_pcs_init` is in, up to `capacity` bytes with
/// its 0, into `path`; how many bytes, without the 0, or 0 when there's no path or it
/// doesn't fit.
size_t proptastic_probes_image(char *path, size_t capacity);

/// Called from each instrumented module's constructor, before `main`, with its counters.
void __sanitizer_cov_8bit_counters_init(uint8_t *start, uint8_t *stop);

/// Called from each instrumented module's constructor, before `main`, with its PC table: two
/// words for each counter, the address of its block and whether that's a function's entry.
void __sanitizer_cov_pcs_init(const uintptr_t *start, const uintptr_t *stop);

/// A comparison of two values 1 byte wide.
void __sanitizer_cov_trace_cmp1(uint8_t left, uint8_t right);
/// A comparison of two values 2 bytes wide.
void __sanitizer_cov_trace_cmp2(uint16_t left, uint16_t right);
/// A comparison of two values 4 bytes wide.
void __sanitizer_cov_trace_cmp4(uint32_t left, uint32_t right);
/// A comparison of two values 8 bytes wide.
void __sanitizer_cov_trace_cmp8(uint64_t left, uint64_t right);

/// A comparison of a constant, `left`, with a value, 1 byte wide.
void __sanitizer_cov_trace_const_cmp1(uint8_t left, uint8_t right);
/// A comparison of a constant, `left`, with a value, 2 bytes wide.
void __sanitizer_cov_trace_const_cmp2(uint16_t left, uint16_t right);
/// A comparison of a constant, `left`, with a value, 4 bytes wide.
void __sanitizer_cov_trace_const_cmp4(uint32_t left, uint32_t right);
/// A comparison of a constant, `left`, with a value, 8 bytes wide.
void __sanitizer_cov_trace_const_cmp8(uint64_t left, uint64_t right);

/// A `switch` the compiler kept as one: `cases` as `proptastic_compares_switch` reads it.
void __sanitizer_cov_trace_switch(uint64_t value, uint64_t *cases);

#endif
