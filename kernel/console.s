; ---------------------------------------------------------------------------
; console.s -- blocking console driver for the memory mapped I/O page
; ---------------------------------------------------------------------------
.include "memory.inc"

.export console_init, console_putc, console_puts, console_getc
.export print_hex8, print_hex16

.segment "CODE"

console_init:
        ; the console needs no setup: the emulator resets CON_STATUS itself
        rts

; --- putc: A = character, blocking ----------------------------------------
console_putc:
        pha
@wait:
        lda     CON_STATUS
        and     #$01            ; TX ready?
        beq     @wait
        pla
        sta     CON_TX
        rts

; --- puts: A/X = pointer to a NUL terminated string ------------------------
console_puts:
        sta     ptr2
        stx     ptr2+1
        ldy     #0
@loop:
        lda     (ptr2),y
        beq     @done
        jsr     console_putc
        iny
        bne     @loop
        inc     ptr2+1          ; crossed a page boundary
        jmp     @loop
@done:
        rts

; --- getc: -> A = character, blocking -------------------------------------
console_getc:
@wait:
        lda     CON_STATUS
        bpl     @wait           ; bit7 clear -> nothing received yet
        lda     CON_RX
        rts

; --- print_hex8: A = byte -> "$XX" style 2 hex digits ----------------------
print_hex8:
        pha
        lsr
        lsr
        lsr
        lsr
        jsr     @nibble
        pla
@nibble:
        and     #$0f
        clc
        adc     #'0'
        cmp     #'9'+1
        bcc     @digit
        adc     #6              ; '9'+1 -> 'A' (carry is set here)
@digit:
        jmp     console_putc

; --- print_hex16: A = low byte, X = high byte -> 4 hex digits --------------
print_hex16:
        sta     tmp0
        stx     tmp1
        lda     tmp1
        jsr     print_hex8
        lda     tmp0
        jmp     print_hex8
