#define _GNU_SOURCE
#include "Probes.h"
#include <dlfcn.h>

typedef struct { uint8_t *start; uint8_t *end; const uintptr_t *pcs; } Module;
static Module modules[512];
static int moduleCount;
static int pcModule;
static uint64_t lastConst, lastOther, compares;

void __sanitizer_cov_8bit_counters_init(uint8_t *start, uint8_t *end) {
  if (moduleCount < 512 && start != end) { modules[moduleCount].start = start; modules[moduleCount].end = end; moduleCount++; }
}
static const uintptr_t *pcsEnd[512];
void __sanitizer_cov_pcs_init(const uintptr_t *start, const uintptr_t *end) {
  if (pcModule < moduleCount && start != end) { pcsEnd[pcModule] = end; modules[pcModule++].pcs = start; }
}
static uint64_t seen[64]; static unsigned seenNext;
#define CMP(name, type) void name(type a, type b) { compares++; lastConst = a; lastOther = b; seen[seenNext++ % 64] = a; }
CMP(__sanitizer_cov_trace_const_cmp1, uint8_t)
CMP(__sanitizer_cov_trace_const_cmp2, uint16_t)
CMP(__sanitizer_cov_trace_const_cmp4, uint32_t)
CMP(__sanitizer_cov_trace_const_cmp8, uint64_t)
CMP(__sanitizer_cov_trace_cmp1, uint8_t)
CMP(__sanitizer_cov_trace_cmp2, uint16_t)
CMP(__sanitizer_cov_trace_cmp4, uint32_t)
CMP(__sanitizer_cov_trace_cmp8, uint64_t)
void __sanitizer_cov_trace_switch(uint64_t value, uint64_t *cases) { compares++; lastOther = value; }
void __sanitizer_cov_trace_div4(uint32_t value) {}
void __sanitizer_cov_trace_div8(uint64_t value) {}
void __sanitizer_cov_trace_gep(uintptr_t index) {}
void __sanitizer_cov_trace_pc_indir(uintptr_t callee) {}

int probes_modules(void) { return moduleCount; }
size_t probes_counters(void) {
  size_t total = 0;
  for (int i = 0; i < moduleCount; i++) total += (size_t)(modules[i].end - modules[i].start);
  return total;
}
size_t probes_reached(void) {
  size_t reached = 0;
  for (int i = 0; i < moduleCount; i++)
    for (uint8_t *c = modules[i].start; c < modules[i].end; c++) reached += *c != 0;
  return reached;
}
void probes_reset(void) {
  for (int i = 0; i < 64; i++) seen[i] = 0;
  for (int i = 0; i < moduleCount; i++)
    for (uint8_t *c = modules[i].start; c < modules[i].end; c++) *c = 0;
  compares = 0;
}
static Dl_info info(int module) {
  Dl_info found = {0};
  if (module < moduleCount && modules[module].pcs) dladdr((void *)modules[module].pcs[0], &found);
  return found;
}
const char *probes_module_image(int module) { Dl_info found = info(module); return found.dli_fname ? found.dli_fname : "-"; }
const char *probes_module_symbol(int module) { Dl_info found = info(module); return found.dli_sname ? found.dli_sname : "-"; }
uint64_t probes_last_const(void) { return lastConst; }
uint64_t probes_last_other(void) { return lastOther; }
uint64_t probes_compares(void) { return compares; }

int probes_saw_const(uint64_t value) {
  for (int i = 0; i < 64; i++) if (seen[i] == value) return 1;
  return 0;
}

/* The executable's own symbol table, read from /proc/self/exe, to name each PC's function. */
#include <elf.h>
#include <fcntl.h>
#include <link.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct { uintptr_t start, end; const char *name; } Symbol;
static Symbol *symbols; static size_t symbolCount; static uintptr_t base;

static int byStart(const void *a, const void *b) {
  uintptr_t x = ((const Symbol *)a)->start, y = ((const Symbol *)b)->start;
  return x < y ? -1 : x > y;
}
static int firstImage(struct dl_phdr_info *info, size_t size, void *data) {
  base = info->dlpi_addr; return 1;
}
static void loadSymbols(void) {
  if (symbols) return;
  dl_iterate_phdr(firstImage, NULL);
  int fd = open("/proc/self/exe", O_RDONLY); struct stat st; fstat(fd, &st);
  const uint8_t *file = mmap(NULL, st.st_size, PROT_READ, MAP_PRIVATE, fd, 0);
  const Elf64_Ehdr *header = (const Elf64_Ehdr *)file;
  const Elf64_Shdr *sections = (const Elf64_Shdr *)(file + header->e_shoff);
  for (int i = 0; i < header->e_shnum; i++) {
    if (sections[i].sh_type != SHT_SYMTAB) continue;
    const Elf64_Sym *table = (const Elf64_Sym *)(file + sections[i].sh_offset);
    size_t count = sections[i].sh_size / sizeof(Elf64_Sym);
    const char *names = (const char *)(file + sections[sections[i].sh_link].sh_offset);
    symbols = calloc(count, sizeof(Symbol));
    for (size_t j = 0; j < count; j++)
      if (ELF64_ST_TYPE(table[j].st_info) == STT_FUNC && table[j].st_value)
        symbols[symbolCount++] = (Symbol){base + table[j].st_value, base + table[j].st_value + table[j].st_size, names + table[j].st_name};
  }
  qsort(symbols, symbolCount, sizeof(Symbol), byStart);
}
static const char *symbolAt(uintptr_t pc) {
  size_t low = 0, high = symbolCount;
  while (low < high) { size_t mid = (low + high) / 2; if (symbols[mid].start <= pc) low = mid + 1; else high = mid; }
  if (low == 0) return NULL;
  const Symbol *found = &symbols[low - 1];
  return pc < found->end || found->start == found->end ? found->name : NULL;
}
/* "$s3Lib5parse…" names module "Lib"; anything else (C, the runtime) is "?". */
static void moduleOf(const char *name, char *out, size_t size) {
  snprintf(out, size, "?");
  if (!name || strncmp(name, "$s", 2) != 0) return;
  const char *p = name + 2; int length = 0;
  while (*p >= '0' && *p <= '9') length = length * 10 + (*p++ - '0');
  if (length > 0 && (size_t)length < size) { memcpy(out, p, length); out[length] = 0; }
}
size_t probes_by_module(char *names, size_t size) {
  loadSymbols();
  char seenNames[64][64]; size_t counts[64]; int kinds = 0; size_t unnamed = 0;
  for (int m = 0; m < moduleCount; m++) {
    size_t n = (size_t)(modules[m].end - modules[m].start);
    for (size_t i = 0; i < n; i++) {
      const char *name = symbolAt(modules[m].pcs[2 * i]);
      if (!name) { unnamed++; continue; }
      char module[64]; moduleOf(name, module, sizeof module);
      int k = 0; while (k < kinds && strcmp(seenNames[k], module)) k++;
      if (k == kinds && kinds < 64) { strcpy(seenNames[kinds], module); counts[kinds++] = 0; }
      counts[k]++;
    }
  }
  names[0] = 0;
  for (int k = 0; k < kinds; k++) {
    char part[96]; snprintf(part, sizeof part, "%s%s=%zu", k ? "," : "", seenNames[k], counts[k]);
    strncat(names, part, size - strlen(names) - 1);
  }
  return unnamed;
}
size_t probes_reached_in(const char *wanted) {
  loadSymbols();
  size_t reached = 0;
  for (int m = 0; m < moduleCount; m++) {
    size_t n = (size_t)(modules[m].end - modules[m].start);
    for (size_t i = 0; i < n; i++) {
      if (!modules[m].start[i]) continue;
      char module[64]; moduleOf(symbolAt(modules[m].pcs[2 * i]), module, sizeof module);
      reached += strcmp(module, wanted) == 0;
    }
  }
  return reached;
}
void probes_dump(const char *wanted) {
  loadSymbols();
  for (int m = 0; m < moduleCount; m++) {
    size_t n = (size_t)(modules[m].end - modules[m].start);
    for (size_t i = 0; i < n; i++) {
      const char *name = symbolAt(modules[m].pcs[2 * i]);
      char module[64]; moduleOf(name, module, sizeof module);
      if (strcmp(module, wanted) == 0)
        printf("  counter %zu pc=%lx flags=%lx hits=%u %s\n", i, (unsigned long)modules[m].pcs[2 * i], (unsigned long)modules[m].pcs[2 * i + 1], modules[m].start[i], name);
    }
  }
  printf("  compares=%llu constants:", (unsigned long long)compares);
  for (int i = 0; i < 64; i++) if (seen[i]) printf(" %llx", (unsigned long long)seen[i]);
  printf("\n"); fflush(stdout);
}
