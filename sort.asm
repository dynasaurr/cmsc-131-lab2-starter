;
; sort.asm - qsort_asm, a recursive quicksort callable from C.
;
; This is your starting point: it assembles and links as-is, so the build
; works before you write any code. Right now it does nothing, which makes
; the benchmark print "NOT SORTED" and "Match: NO". Your job is to replace
; that with the sort described below.
;
; The contract, from bench.c:
;
;       int n                     [ebp+12]
;       int *arr                  [ebp+8]
;
; Sort n 32-bit signed integers in place, ascending. This is the C-facing
; routine. It must obey cdecl (prologue, args at [ebp+8]+, return in eax,
; preserve ebx/esi/edi/ebp, clean arguments after every call it makes). The
; manual lets you use any convention you document for the internal recursive
; routine, but the outer one is fixed.
;
; Requirements from the manual:
;
;   * Recursive. An iterative sort with an explicit stack array does not
;     satisfy the activity.
;   * Lomuto partition with the last element as pivot (the manual's scheme).
;   * No calls into the C standard library.
;   * Clean the arguments off the stack after each call. The next pop
;     otherwise loads an argument into a register you promised to
;     preserve, and the outer call's array base is gone.
;
; The manual's pseudocode:
;
;   qsort(arr, lo, hi):
;       if lo >= hi: return
;       p = partition(arr, lo, hi)
;       qsort(arr, lo, p - 1)
;       qsort(arr, p + 1, hi)
;
;   partition(arr, lo, hi):
;       pivot = arr[hi]
;       i = lo - 1
;       for j = lo to hi - 1:
;           if arr[j] <= pivot:
;               i = i + 1
;               swap arr[i], arr[j]
;       swap arr[i + 1], arr[hi]
;       return i + 1
;

; Windows C puts a leading underscore on every exported name. Linux C does
; not. The Makefile passes -d ELF_TYPE on Linux. This block then respells
; the names below to match. asm_io.inc does the same for _asm_main in the
; bootcamp blocks. Leave this block alone.
%ifdef ELF_TYPE
  %define _qsort_asm qsort_asm
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

segment .text
        global  _qsort_asm
_qsort_asm:
        enter   0,0
        pusha

        ;
        ; TODO: sort.
        ;
        ; Remember the array elements are four bytes, so index with a *4
        ; scale. The first thing to handle is the empty and single-element
        ; arrays: n <= 1 sorts itself.
        ;

        mov     eax, [ebp+12]           ; n
        cmp     eax, 2
        jl      .done                   ; n <= 1 is already sorted
        dec     eax                     ; hi = n - 1
        push    eax                     ; hi   (args pushed right to left)
        push    dword 0                 ; lo
        push    dword [ebp+8]           ; arr
        call    qsort_inner
        add     esp, 12                 ; caller removes 3 args x 4 bytes
.done:

        popa
        mov     eax, 0
        leave
        ret

;
; qsort_inner(int *arr, int lo, int hi)   internal, cdecl-style, caller cleans
;
; Frame of one call (high addresses first):
;       [ebp+16] hi
;       [ebp+12] lo
;       [ebp+8]  arr
;       [ebp+4]  return address
;       [ebp+0]  saved ebp
;       [ebp-4]  local p (partition index, must survive the first recursive call)
;       [ebp-8]  saved ebx
;       [ebp-12] saved esi
;       [ebp-16] saved edi
;
; Registers: esi = arr, edi = hi, eax = j, ecx = i+1, edx = pivot, ebx = scratch.
; ebx/esi/edi are callee-saved, so they are pushed on entry and popped on exit.
;
qsort_inner:
        enter   4, 0                    ; 4 bytes for local p at [ebp-4]
        push    ebx
        push    esi
        push    edi

        mov     esi, [ebp+8]            ; arr
        mov     edi, [ebp+16]           ; hi
        mov     ecx, [ebp+12]           ; lo
        cmp     ecx, edi
        jge     .exit                   ; if lo >= hi: return

        ; ---- Lomuto partition, pivot = arr[hi] ----
        mov     edx, [esi+edi*4]        ; pivot
        mov     eax, ecx                ; j = lo (ecx = i+1 = lo initially)
.loop:
        cmp     eax, edi
        jge     .endloop                ; for j = lo .. hi-1
        mov     ebx, [esi+eax*4]        ; arr[j]
        cmp     ebx, edx
        jg      .skip                   ; SIGNED compare: arr[j] > pivot
        xchg    ebx, [esi+ecx*4]        ; ebx = arr[i+1], arr[i+1] = arr[j]
        mov     [esi+eax*4], ebx        ; arr[j] = old arr[i+1]
        inc     ecx                     ; i = i + 1
.skip:
        inc     eax
        jmp     .loop
.endloop:
        mov     ebx, [esi+edi*4]        ; swap arr[i+1] with arr[hi]
        xchg    ebx, [esi+ecx*4]
        mov     [esi+edi*4], ebx
        mov     [ebp-4], ecx            ; p = i + 1 (ecx dies at the call)

        ; ---- qsort(arr, lo, p-1) ----
        lea     eax, [ecx-1]
        push    eax                     ; hi = p - 1
        push    dword [ebp+12]          ; lo
        push    esi                     ; arr
        call    qsort_inner
        add     esp, 12

        ; ---- qsort(arr, p+1, hi) ----
        mov     ecx, [ebp-4]            ; reload p
        push    dword [ebp+16]          ; hi
        lea     eax, [ecx+1]
        push    eax                     ; lo = p + 1
        push    esi                     ; arr (esi preserved by callee)
        call    qsort_inner
        add     esp, 12

.exit:
        pop     edi                     ; restore in reverse order
        pop     esi
        pop     ebx
        leave
        ret