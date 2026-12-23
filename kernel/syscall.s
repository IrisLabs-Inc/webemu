; ---------------------------------------------------------------------------
; syscall.s -- the fixed syscall jump table at $FF80
;
; A user program calls a service with JMP/JSR to the entry point below.
; Arguments live in A/X and in the sys_ptr / sys_len zero page locations,
; results come back in A/X. Everything is little endian.
; ---------------------------------------------------------------------------
.include "memory.inc"

.import console_putc, console_puts, console_getc, print_hex16
.import alloc, free

.segment "CODE"

; A/X already hold the arguments of these, so they jump straight through.
sys_puts:
        lda     sys_ptr
        ldx     sys_ptr+1
        jmp     console_puts

sys_ticks:
        lda     TICK_LO
        ldx     TICK_HI
        jmp     print_hex16

sys_alloc:
        lda     sys_len
        ldx     sys_len+1
        jmp     alloc

sys_free:
        lda     sys_ptr
        ldx     sys_ptr+1
        jmp     free

sys_exit:
        lda     #1
        sta     HALT_REG
@hang:  jmp     @hang

sys_peek:
        ldy     #0
        lda     (sys_ptr),y
        rts

sys_poke:
        ldy     #0
        lda     sys_len         ; low byte of sys_len is the value
        sta     (sys_ptr),y
        rts

; --- the table itself, one JMP per 3 bytes --------------------------------
.segment "SYSCALLS"
        jmp     console_putc    ; $FF80 SYS_PUTC
        jmp     sys_puts        ; $FF83 SYS_PUTS
        jmp     console_getc    ; $FF86 SYS_GETC
        jmp     print_hex16     ; $FF89 SYS_PRINTH
        jmp     sys_ticks       ; $FF8C SYS_TICKS
        jmp     sys_alloc       ; $FF8F SYS_ALLOC
        jmp     sys_free        ; $FF92 SYS_FREE
        jmp     sys_exit        ; $FF95 SYS_EXIT
        jmp     sys_peek        ; $FF98 SYS_PEEK
        jmp     sys_poke        ; $FF9B SYS_POKE
