;
; search.asm - bsearch_asm, a recursive binary search callable from C.
;
; This is your starting point: it assembles and links as-is, so the build
; works before you write any code. Right now it always returns 0, which
; makes the benchmark report a match at index 0 for any key. Your job is to
; replace that with the search described below.
;
; The contract, from bench.c:
;
;       int key                    [ebp+16]
;       int n                      [ebp+12]
;       int *arr                   [ebp+8]
;
; Return the index of key in the sorted array, or -1 if it is absent.
; Preserve ebx/esi/edi/ebp, return in eax, and obey cdecl for the outer
; routine (the internal recursive one may use any convention you document).
;
; Requirements from the manual:
;
;   * Recursive.
;   * Compute the midpoint as lo + (hi - lo) / 2, never (lo + hi) / 2.
;     The sum can overflow 32 bits on large arrays. The difference cannot.
;     This exact bug lived in the Java standard library for nine years.
;   * An absent key returns -1.
;   * An empty array and a single-element array must behave.
;   * No calls into the C standard library.
;
; The manual's pseudocode:
;
;   bsearch(arr, lo, hi, key):
;       if lo > hi: return -1
;       mid = lo + (hi - lo) / 2
;       if arr[mid] == key: return mid
;       if arr[mid] < key:  return bsearch(arr, mid + 1, hi, key)
;       else:               return bsearch(arr, lo, mid - 1, key)
;

; Windows C puts a leading underscore on every exported name. Linux C does
; not. The Makefile passes -d ELF_TYPE on Linux. This block then respells
; the names below to match. asm_io.inc does the same for _asm_main in the
; bootcamp blocks. Leave this block alone.
%ifdef ELF_TYPE
  %define _bsearch_asm bsearch_asm
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

segment .text
        global  _bsearch_asm
_bsearch_asm:
        enter   4,0             ; one local: [ebp-4] holds the result
        pusha

        mov     eax, [ebp+12]   ; n
        dec     eax             ; hi = n - 1
        push    dword [ebp+16]  ; key   (args pushed right to left)
        push    eax             ; hi
        push    dword 0         ; lo
        push    dword [ebp+8]   ; arr
        call    bsearch_inner
        add     esp, 16         ; caller removes 4 args x 4 bytes
        mov     [ebp-4], eax    ; popa will overwrite eax, so park the
                                ; result in the local

        popa
        mov     eax, [ebp-4]
        leave
        ret

;
; bsearch_inner(int *arr, int lo, int hi, int key)   internal, cdecl-style,
; caller cleans
;
; Frame of one call (high addresses first):
;       [ebp+20] key
;       [ebp+16] hi
;       [ebp+12] lo
;       [ebp+8]  arr
;       [ebp+4]  return address
;       [ebp+0]  saved ebp
;       [ebp-4]  local result (survives the recursive call and popa)
;
bsearch_inner:
        enter   4,0
        pusha

        ; Base case first: lo > hi is an empty range, the key is absent.
        mov     eax, [ebp+12]           ; lo
        cmp     eax, [ebp+16]           ; hi
        jg      .absent

        ; mid = lo + (hi - lo) / 2, never (lo + hi) / 2. The sum can
        ; overflow 32 bits on large arrays; the difference cannot. This
        ; exact bug lived in the Java standard library for nine years.
        ; The base case has run, so hi - lo >= 0 here and shr halves it.
        mov     eax, [ebp+16]           ; hi
        sub     eax, [ebp+12]           ; hi - lo
        shr     eax, 1                  ; (hi - lo) / 2
        add     eax, [ebp+12]           ; eax = mid

        mov     ecx, [ebp+8]            ; arr
        mov     ebx, [ecx + eax*4]      ; arr[mid]
        cmp     ebx, [ebp+20]           ; key, signed: elements may be
        je      .park                   ; negative. equal: eax holds mid
        jl      .go_right               ; arr[mid] < key: right half

        ; key < arr[mid]: search the left half.
        mov     ebx, eax
        dec     ebx                     ; hi = mid - 1
        push    dword [ebp+20]          ; key
        push    ebx                     ; hi
        push    dword [ebp+12]          ; lo
        push    dword [ebp+8]           ; arr
        call    bsearch_inner
        add     esp, 16
        jmp     .park

.go_right:
        ; arr[mid] < key: search the right half.
        mov     ebx, eax
        inc     ebx                     ; lo = mid + 1
        push    dword [ebp+20]          ; key
        push    dword [ebp+16]          ; hi
        push    ebx                     ; lo
        push    dword [ebp+8]           ; arr
        call    bsearch_inner
        add     esp, 16
        jmp     .park

.absent:
        mov     eax, -1

.park:
        mov     [ebp-4], eax
        popa
        mov     eax, [ebp-4]
        leave
        ret
