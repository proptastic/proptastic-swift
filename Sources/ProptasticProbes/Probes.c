// The callbacks sanitizer coverage calls, and what Swift reads of what they keep: see
// ProptasticProbes.h. Each callback does as little as it can, as they run before `main` or on
// every comparison the instrumented code makes.

#if defined(__linux__)
#define _GNU_SOURCE
#endif

#include "ProptasticProbes.h"

#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

/// The process's regions of counters: one byte for each edge.
static ProptasticRegions counters;

/// The process's regions of the PC table: two words for each counter.
static ProptasticRegions pcs;

/// Where the process's comparisons are kept.
static ProptasticCompare compareEntries[PROPTASTIC_COMPARES];

/// The process's comparisons.
static ProptasticCompares compares = {compareEntries, PROPTASTIC_COMPARES, 0, false};

bool proptastic_regions_keep(ProptasticRegions *regions, uintptr_t start, size_t length) {
  regions->calls++;
  for (size_t index = 0; index < regions->kept; index++) {
    if (regions->starts[index] == start) {
      return false;
    }
  }
  if (regions->kept == PROPTASTIC_REGIONS) {
    return false;
  }
  regions->starts[regions->kept] = start;
  regions->lengths[regions->kept] = length;
  regions->kept++;
  return true;
}

size_t proptastic_regions_total(const ProptasticRegions *regions) {
  size_t total = 0;
  for (size_t index = 0; index < regions->kept; index++) {
    total += regions->lengths[index];
  }
  return total;
}

size_t proptastic_regions_copy(const ProptasticRegions *regions, uint8_t *into, size_t capacity) {
  size_t copied = 0;
  for (size_t index = 0; index < regions->kept; index++) {
    size_t length = regions->lengths[index];
    size_t room = capacity - copied;
    size_t taken = length < room ? length : room;
    memcpy(into + copied, (const uint8_t *)regions->starts[index], taken);
    copied += taken;
  }
  return copied;
}

void proptastic_compares_arm(ProptasticCompares *kept, bool armed) {
  __atomic_store_n(&kept->next, 0, __ATOMIC_RELAXED);
  __atomic_store_n(&kept->armed, armed, __ATOMIC_RELAXED);
}

void proptastic_compares_keep(ProptasticCompares *kept, ProptasticCompare compare) {
  if (!__atomic_load_n(&kept->armed, __ATOMIC_RELAXED)) {
    return;
  }
  size_t index = __atomic_fetch_add(&kept->next, 1, __ATOMIC_RELAXED);
  if (index < kept->capacity) {
    kept->entries[index] = compare;
  }
}

void proptastic_compares_switch(
    ProptasticCompares *kept, uint64_t value, const uint64_t *cases, uintptr_t caller) {
  uint8_t width = (uint8_t)(cases[1] / 8);
  for (uint64_t index = 0; index < cases[0]; index++) {
    ProptasticCompare compare = {cases[2 + index], value, caller, width, true};
    proptastic_compares_keep(kept, compare);
  }
}

size_t proptastic_compares_take(
    ProptasticCompares *kept, ProptasticCompare *into, size_t capacity) {
  size_t made = __atomic_exchange_n(&kept->next, 0, __ATOMIC_RELAXED);
  size_t held = made < kept->capacity ? made : kept->capacity;
  size_t taken = held < capacity ? held : capacity;
  memcpy(into, kept->entries, taken * sizeof(ProptasticCompare));
  return taken;
}

size_t proptastic_probes_counters(void) { return proptastic_regions_total(&counters); }

size_t proptastic_probes_init_calls(void) { return counters.calls; }

size_t proptastic_probes_snapshot(uint8_t *counts, size_t capacity) {
  return proptastic_regions_copy(&counters, counts, capacity);
}

void proptastic_probes_reset(void) {
  for (size_t index = 0; index < counters.kept; index++) {
    memset((uint8_t *)counters.starts[index], 0, counters.lengths[index]);
  }
}

size_t proptastic_probes_pc_entries(void) { return proptastic_regions_total(&pcs); }

size_t proptastic_probes_pcs(uintptr_t *words, size_t capacity) {
  size_t copied = 0;
  for (size_t index = 0; index < pcs.kept; index++) {
    size_t length = 2 * pcs.lengths[index];
    size_t room = capacity - copied;
    size_t taken = length < room ? length : room;
    memcpy(words + copied, (const uintptr_t *)pcs.starts[index], taken * sizeof(uintptr_t));
    copied += taken;
  }
  return copied;
}

void proptastic_probes_arm_compares(bool armed) { proptastic_compares_arm(&compares, armed); }

size_t proptastic_probes_take_compares(ProptasticCompare *into, size_t capacity) {
  return proptastic_compares_take(&compares, into, capacity);
}

uintptr_t proptastic_probes_anchor(void) { return (uintptr_t)&__sanitizer_cov_pcs_init; }

size_t proptastic_probes_image(char *path, size_t capacity) {
  Dl_info found = {0};
  bool named = dladdr((void *)&__sanitizer_cov_pcs_init, &found) && found.dli_fname;
  int written = snprintf(path, capacity, "%s", named ? found.dli_fname : "");
  return written > 0 && (size_t)written < capacity ? (size_t)written : 0;
}

void __sanitizer_cov_8bit_counters_init(uint8_t *start, uint8_t *stop) {
  proptastic_regions_keep(&counters, (uintptr_t)start, (size_t)(stop - start));
}

void __sanitizer_cov_pcs_init(const uintptr_t *start, const uintptr_t *stop) {
  proptastic_regions_keep(&pcs, (uintptr_t)start, (size_t)(stop - start) / 2);
}

/// Keeps a comparison the callback for `width` bytes was called with, from where it returns to.
#define PROPTASTIC_COMPARE(name, type, width, constant)                                          \
  void name(type left, type right) {                                                             \
    ProptasticCompare compare = {                                                                \
        left, right, (uintptr_t)__builtin_return_address(0), width, constant};                   \
    proptastic_compares_keep(&compares, compare);                                                \
  }

PROPTASTIC_COMPARE(__sanitizer_cov_trace_cmp1, uint8_t, 1, false)
PROPTASTIC_COMPARE(__sanitizer_cov_trace_cmp2, uint16_t, 2, false)
PROPTASTIC_COMPARE(__sanitizer_cov_trace_cmp4, uint32_t, 4, false)
PROPTASTIC_COMPARE(__sanitizer_cov_trace_cmp8, uint64_t, 8, false)
PROPTASTIC_COMPARE(__sanitizer_cov_trace_const_cmp1, uint8_t, 1, true)
PROPTASTIC_COMPARE(__sanitizer_cov_trace_const_cmp2, uint16_t, 2, true)
PROPTASTIC_COMPARE(__sanitizer_cov_trace_const_cmp4, uint32_t, 4, true)
PROPTASTIC_COMPARE(__sanitizer_cov_trace_const_cmp8, uint64_t, 8, true)

void __sanitizer_cov_trace_switch(uint64_t value, uint64_t *cases) {
  if (!__atomic_load_n(&compares.armed, __ATOMIC_RELAXED)) {
    return;
  }
  proptastic_compares_switch(
      &compares, value, cases, (uintptr_t)__builtin_return_address(0));
}
