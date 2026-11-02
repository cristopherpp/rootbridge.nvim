# Benchmark report

Measured on 2026-11-01: Linux 7.2.11-arch1-1 x86_64, Intel Core i3-1215U,
Neovim 0.12.6, LuaJIT 2.1.1792588164. Files were local temporary fixtures.
CPU frequency and other host work were not controlled. These are observations,
not latency guarantees or statistically significant performance claims.

## Original benchmark comparison

The pre-change suite passed 53 tests. Its first benchmark run took 844.46 ms
for 10,000 cached path resolutions. That initial timing was not representative:
three subsequent runs of the original HEAD in a temporary checkout took 330.29,
328.07 and 356.35 ms. Current-code measurements also varied substantially,
from 321.50 to 911.74 ms across the session.

For a direct comparison, the **unchanged original benchmark script** was run
against original HEAD and current code alternately, in separate fresh processes:

| Pair | Original (ms / 10,000) | Current (ms / 10,000) |
| --- | ---: | ---: |
| 1 | 752.70 | 447.86 |
| 2 | 485.97 | 597.78 |
| 3 | 527.08 | 400.73 |

Median: original 527.08 ms; current 447.86 ms. Variability exceeds the difference,
and one pair regressed. **No speedup is established.** The new cache adds bounded
LRU bookkeeping and still performs defensive copies. The principal verified
performance properties are bounded storage and no repository enumeration during
context, scope, or profile calls (also covered by regression tests).

## Synthetic project sizes

`tests/benchmark.lua` creates 10/100/1000 declared npm packages, each with one
manifest and four source files. Fixture creation is excluded. Cold resolution is
the average of ten cache-cleared requests; other columns show batch totals.
The benchmark raises enumeration budgets to 1200 packages / 10000 traversal
steps so the largest fixture can finish; production defaults stay at 256 / 4096.

Medians of three sequential runs of the expanded benchmark:

| Packages / source files | Cold context (ms) | Cached ×1000 (ms) | Scope ×1000 (ms) | Profile ×100 (ms) | Enumerate (ms) |
| --- | ---: | ---: | ---: | ---: | ---: |
| 10 / 40 | 2.081 | 39.22 | 40.73 | 25.77 | 1.51 |
| 100 / 400 | 1.511 | 48.32 | 69.12 | 21.51 | 3.11 |
| 1000 / 4000 | 2.206 | 41.75 | 40.40 | 21.36 | 40.55 |

Enumeration returned every declared member in these fixtures with 22/202/2002
traversal steps, respectively. Its cost grows with requested membership; it is
synchronous and explicitly on demand. Context resolution follows ancestor chains
and reuses marker/manifest caches; it does not traverse sibling packages.

## Reproduction

```sh
nvim --clean --headless -u tests/minimal_init.lua -l tests/run.lua
nvim --clean --headless -u tests/minimal_init.lua -l tests/benchmark.lua
stylua --check lua plugin tests
```

In a sandbox with a read-only Neovim state directory, set `XDG_STATE_HOME` and
`NVIM_LOG_FILE` to writable temporary locations before launching Neovim. Repeat
benchmarks on an idle machine with controlled CPU frequency before attributing
small timing differences to implementation changes.
