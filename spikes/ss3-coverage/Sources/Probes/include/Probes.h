#include <stdint.h>
#include <stddef.h>
/// How many modules registered counters, and how many counters in all.
int probes_modules(void);
size_t probes_counters(void);
/// How many counters are non-zero, then zero them all.
size_t probes_reached(void);
void probes_reset(void);
/// The image (shared object or executable) a module's first counter's PC is in.
const char *probes_module_image(int module);
/// The name of the function a module's first PC is in.
const char *probes_module_symbol(int module);
/// The last compare traced with a constant, and how many compares were traced.
uint64_t probes_last_const(void);
uint64_t probes_last_other(void);
uint64_t probes_compares(void);
/// Whether a compare against this constant was traced since the last reset.
int probes_saw_const(uint64_t value);
/// Counters per Swift module, by the mangled name of the function each counter's PC is in:
/// fills `names` (comma-separated `module=count` pairs) and returns how many PCs had no symbol.
size_t probes_by_module(char *names, size_t size);
/// Counters reached since the last reset in one module only.
size_t probes_reached_in(const char *module);
/// Prints each counter of one module, its symbol and whether it was reached; and every traced constant.
void probes_dump(const char *module);
