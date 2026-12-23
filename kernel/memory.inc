; ---------------------------------------------------------------------------
; memory.inc -- memory map and zero-page layout for the webemu kernel
;
; Address space (64 KiB):
;
;   $0000-$00FF  page 0   kernel ZP scratch + user ZP ($40-$FF)
;   $0100-$01FF  page 1   hardware stack
;   $0200-$03FF  kernel RAM (BSS variables, shell line buffer)
;   $0400-$7FFF  heap     (managed by alloc.s)
;   $8000-$FEFF  ROM      kernel code + rodata
;   $FF00-$FF0F  I/O page (owned by the emulator, overlayed on ROM)
;   $FF10-$FF7F  unused (filled with $00 in the ROM image)
;   $FF80-$FFF9  ROM      syscall jump table
;   $FFFA-$FFFF  ROM      CPU vectors (NMI, RESET, IRQ/BRK)
; ---------------------------------------------------------------------------

; --- console / timer I/O registers (emulator owned) ------------------------
CON_STATUS = $FF00     ; read: bit7 = RX byte available, bit0 = TX ready to accept
CON_RX     = $FF01     ; read: next input byte (clears RX flag)
CON_TX     = $FF02     ; write: output byte
TICK_LO    = $FF03     ; read: jiffy counter (60 Hz) low byte
TICK_HI    = $FF04     ; read: jiffy counter high byte
RND_DATA   = $FF05     ; read: pseudo random byte
HALT_REG   = $FF06     ; write any value -> emulator stops the CPU

; --- syscall jump table (fixed entry points, JMP <handler>) ----------------
SYS_PUTC    = $FF80    ; A  = character
SYS_PUTS    = $FF83    ; [sys_ptr] -> NUL terminated string
SYS_GETC    = $FF86    ; -> A = character (blocks)
SYS_PRINTH  = $FF89    ; A/X = value -> prints 4 hex digits
SYS_TICKS   = $FF8C    ; -> A = ticks low, X = ticks high
SYS_ALLOC   = $FF8F    ; [sys_len] -> A/X = pointer or $0000
SYS_FREE    = $FF92    ; [sys_ptr] = block payload pointer
SYS_EXIT    = $FF95    ; halt the machine
SYS_PEEK    = $FF98    ; [sys_ptr] -> A = byte
SYS_POKE    = $FF9B    ; [sys_ptr] = address, [sys_len] low byte = value

; --- zero page -------------------------------------------------------------
ptr1       = $00       ; 2 bytes, general pointer (kernel)
ptr2       = $02       ; 2 bytes, general pointer (kernel)
ptr3       = $04       ; 2 bytes, general pointer (kernel)
tmp0       = $06       ; scratch
tmp1       = $07
tmp2       = $08
tmp3       = $09
con_tmp    = $0A       ; console / shell scratch
tmp4       = $0B       ; extra scratch (allocator)
tmp5       = $0C
sh_ptr     = $10       ; 2 bytes, shell parse cursor
sh_tok     = $12       ; 2 bytes, current command token
al_prev    = $20       ; 2 bytes, allocator: previous block
al_cur     = $22       ; 2 bytes, allocator: current block
al_next    = $24       ; 2 bytes, allocator: scratch
sys_ptr    = $30       ; 2 bytes, syscall argument: pointer
sys_len    = $32       ; 2 bytes, syscall argument: length / value
; $40-$FF is reserved for user programs

; --- kernel RAM layout -----------------------------------------------------
HEAP_START  = $0400    ; first byte of the heap
HEAP_END    = $8000    ; first byte past the heap (exclusive)

; --- shell -----------------------------------------------------------------
SH_LINE_MAX = 64       ; max bytes in an input line (incl. NUL)

NL          = $0A      ; line feed is the kernel's newline
