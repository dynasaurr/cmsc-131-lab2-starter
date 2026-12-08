<!--no-pdf-->
# CMSC 131 Lab 2 Starter

[![lab2-checks](https://github.com/WhiteLicorice/cmsc-131-lab2-starter/actions/workflows/test.yml/badge.svg)](https://github.com/WhiteLicorice/cmsc-131-lab2-starter/actions/workflows/test.yml)

A C-callable library of sort, search, and utility routines in assembly. The manual is the assignment. This file is the repository's own notes.

## Layout

```text
Makefile       platform preamble and build rules
bench.c        provided: file I/O, timing, the C-side comparison, the hostile caller
cdecl.h        provided: the calling-convention macros
LICENSE        provided
sort.asm       yours
search.asm     yours
util.asm       yours
run_tests.sh   provided: the correctness gate
tests/         provided: the test corpus
```

## What to Run

On Windows, run these commands in Git Bash, the shell from Block 1. In that
shell, `make` is your alias for `mingw32-make`. On Linux, use your terminal.

```bash
make
make check
```

`make` builds `bench`. `make check` builds, then runs `./run_tests.sh`,
which reports each check and exits nonzero when any of them fail. Each run
is captured first. Its exit status is read before its text is examined,
so a program that prints the right line and then crashes still fails.

## Reading a First Run

The assembly files ship as stubs that assemble and link as-is, so the build
works before you write any code. Right now they do nothing useful, and 19
of the 36 checks fail. The seventeen that pass prove little. Four are files
that arrive empty, single-element, or already sorted. `gcd(0, 0)` expects 0.
The hostile caller cannot be upset by a stub that touches no register. The
rest are argument and file refusals that the harness performs before any
assembly runs. That red run is the correct starting state for a starter. The
badge stays red until you implement the routines.

The provided files are fixtures. The grader compares your fork against the
starter. An edit to `bench.c`, `Makefile`, `run_tests.sh`, or a `tests/`
file appears as a diff in the open.

## Documentation

The three sections at the end of this file are yours. Complete Design Notes
and Subsystem Ownership before the Week 1 progress report. Complete Quirks
and Issues before the Week 3 progress report. Each section says what it
needs. Leave the rest of this file as it is.

---

## Design Notes

Complete this section before the Week 1 progress report and finish it by
Week 3. The syllabus asks for problem analysis, a solution architecture,
and an estimated timeline. The manual's Deliverables section lists what
this activity adds. Keep each part short. Update it when the plan changes.

### Problem analysis

The four routines `bench.c` expects, all cdecl, all returning in `eax`:

| Routine                                  | Arguments                | Returns                                                                                  |
|------------------------------------------|--------------------------|------------------------------------------------------------------------------------------|
| `qsort_asm(int *arr, int n)`             | array, element count     | nothing; sorts `arr` in place, ascending, signed                                         |
| `bsearch_asm(int *arr, int n, int key)`  | sorted array, count, key | index of `key`, or -1 if absent                                                          |
| `gcd_asm(int a, int b)`                  | two nonnegative ints     | greatest common divisor; also sets the global `gcd_depth` to the deepest recursion level |
| `sum_range_asm(int lo, int hi)`          | range bounds             | sum of `lo..hi` inclusive; calls `bench_callback` once per call from C                   |

Each C-facing routine is a thin cdecl wrapper that pushes explicit arguments
and calls an internal recursive routine (`qsort_inner`, `bsearch_inner`,
`gcd_inner`, `sum_range_inner`). The caller removes the arguments after
every call (`add esp, 12` or `add esp, 16` or `add esp, 8`).

Registers preserved, and why:

- `qsort_inner` uses `ebx`, `esi` and `edi` for the array base, the hi bound
  and scratch, so it pushes all three on entry and pops them in reverse
  order on exit. A recursive call that destroyed `esi` would corrupt the
  outer call's array base.
- `qsort_asm`, `bsearch_asm`, `bsearch_inner`, `gcd_asm`, `gcd_inner`,
  `sum_range_asm` and `sum_range_inner` wrap their bodies in `pusha` /
  `popa`, which saves every general register. `popa` also restores `eax`,
  so each of these first parks its result in a local at `[ebp-4]` and
  reloads it into `eax` after `popa`.
- `esp` and `ebp` are restored by `leave`, and every call site cleans its
  own arguments, which is what `bench --hostile` checks.

### Solution architecture

Stack frame of one `qsort_inner` call (addresses grow downward):

```text
        higher addresses
        +--------------------+
ebp+16  | hi                 |  argument 3
ebp+12  | lo                 |  argument 2
ebp+8   | arr                |  argument 1
ebp+4   | return address     |  pushed by call
ebp+0   | saved ebp          |  pushed by enter
ebp-4   | local p            |  partition index, survives the 1st recursive call
ebp-8   | saved ebx          |
ebp-12  | saved esi          |
ebp-16  | saved edi          |  <- esp
        +--------------------+
        lower addresses
```

Inside the routine `esi` = `arr`, `edi` = `hi`, `eax` = `j`, `ecx` = `i+1`,
`edx` = pivot, `ebx` = scratch. `ecx` is lost across the first recursive
call, which is why `p` lives in `[ebp-4]` and is reloaded before the second
call.

Why `sum_range_asm` is reentrant: it has no `.data` or `.bss` storage that
changes. `lo`, `hi`, the partial sum and the result all live in registers or
in the call's own stack frame (`[ebp-4]`). `bench_callback` is called once
in the outer routine, and the recursion happens in `sum_range_inner`, which
never calls it. When the callback starts a second `sum_range_asm`, that call
gets its own frames and cannot touch the first one's. A non-reentrant
version would accumulate into a global such as `total: resd 1`. The second
call would reset and overwrite it mid-flight, so the first call would
return the wrong sum.

### Measurements

The ratio `bench` reports (`qsort_asm` time / C `qsort` time, mean of 200
runs). Lower is better for us.

| File              | Ratio   |
|-------------------|---------|
| `random1000.txt`  | 0.81x   |
| `sorted1000.txt`  | 132.85x |
| `reverse1000.txt` | 68.55x  |
| `duplicates.txt`  | 39.59x  |
| `identical.txt`   | 66.99x  |

**Worst case:** `sorted1000.txt`. Lomuto partitioning with the last element
as pivot picks the maximum of a sorted range. Every partition therefore puts
all n-1 other elements on one side, so the sort does about n²/2 comparisons
instead of n log n, and recursion goes about n frames deep. That is 3.026 ms
per sort versus 0.044 ms on random input.

`identical.txt` degrades the same way because `arr[j] <= pivot` is true for
every element. `reverse1000.txt` also degrades, since the pivot is the
minimum, but it is about half the cost of sorted input: after the pivot is
swapped to the front, the next partition sees the maximum as pivot, so only
every other partition is the cheap-to-write kind.

Measured: `sorted1000.txt` is the worst case at 132.85x. `identical.txt`
(66.99x) is imprecise because C's qsort time rounds to 0.000 ms at 100
elements, so that ratio divides by a near-zero value.

**Improvement:** a median-of-three pivot. Compare `arr[lo]`, `arr[mid]` and
`arr[hi]`, swap the median into `arr[hi]`, then partition as before. This
brings sorted and reverse input back to about O(n log n), so we estimate the
sorted ratio drops from about 133x to roughly 1x, in line with random input
(0.81x). It does not fix `identical.txt`, because the pivot still equals
every element; that needs a three-way partition.

### Timeline

One line per week. Name the subsystem each week finishes and the member
who owns it.

| Week | Goal | Owner |
|---|---|---|
| 1 | | |
| 2 | | |
| 3 | | |
| 4 | Defense | |

## Subsystem Ownership

Complete this section before the Week 1 progress report. The manual lists
the three subsystems. Each member owns one. In a group of four, two members
share one. The commit history must agree with this table.

| Subsystem                                                    | Owner                 |
|--------------------------------------------------------------|-----------------------|
| Sorting (`qsort_asm` and its partition)                      | Nicole Ashley Dy      |
| Searching (`bsearch_asm`, `gcd_asm`)                         | Dan Guevara           |
| Convention and measurement (`sum_range_asm`, the benchmarks) | Francis Nikolai Arceo |

## Quirks and Issues

Complete this section before the Week 3 progress report. The syllabus asks
for documentation of quirks and issues with the complete implementation.
One entry per item. State what happens, what causes it, and what the group
did about it.

### Known issues

- **Sorted, reverse and identical input are O(n²).** Lomuto with the last
  element as pivot gives maximally unbalanced partitions on these inputs,
  and recursion depth reaches about n. We kept the manual's scheme and
  documented the cause and the median-of-three fix in Design Notes.
- **`gcd_asm` is not reentrant.** It writes the global `gcd_depth`, which
  the manual requires. It is diagnostic only and not part of the result,
  and only `sum_range_asm` is required to be reentrant.
- **The `identical.txt` ratio is imprecise.** C's qsort time prints as
  0.000 ms at 100 elements, so the ratio divides by a rounded-down value.
  We report it but do not rely on it.

### Quirks

- **`popa` overwrites `eax`.** The starter's stubs end with `popa` then
  `mov eax, 0`. For routines that return a value, `popa` would restore the
  caller's old `eax` and lose the result. We store the result in a local at
  `[ebp-4]` before `popa` and reload it into `eax` afterward.
- **Two register-saving styles.** `qsort_inner` pushes only `ebx`, `esi` and
  `edi` since those are the callee-saved registers it uses. The other
  routines use `pusha` / `popa` for simplicity, at the cost of 32 extra
  bytes of stack per recursive call.
- **Signed comparisons everywhere.** The partition loop uses `jg`, and the
  search uses `jl` and `je`, because arrays can hold negative values
  (`extremes.txt`). Unsigned jumps would mis-sort `INT_MIN`.
- **`cdq` before `idiv` in `gcd_inner`.** `mov edx, 0` is only valid for a
  nonnegative dividend. We use `cdq` as the manual recommends.