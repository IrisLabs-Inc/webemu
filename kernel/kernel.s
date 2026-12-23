; ---------------------------------------------------------------------------
; kernel.s -- reset / interrupt handling and boot
; ---------------------------------------------------------------------------
.include "memory.inc"

.export reset, nmi, irq
.export irq_count, brk_hook, int_exit
.import console_init, console_puts, console_putc
.import alloc_init
.import shell_run

.segment "BSS"
irq_count: .res 1            ; number of IRQs taken since reset
brk_hook:  .res 2            ; user hook for BRK (default: brk_default)

.segment "CODE"

; --- reset -----------------------------------------------------------------
reset:
        ldx     #$ff
        txs                     ; stack at $01FF
        sei
        cld                     ; decimal mode off, 6502 native
        lda     #0
        sta     irq_count
        lda     #<brk_default
        sta     brk_hook
        lda     #>brk_default
        sta     brk_hook+1
        jsr     console_init
        jsr     alloc_init
        lda     #<banner
        ldx     #>banner
        jsr     console_puts
        jmp     shell_run       ; never returns

; --- NMI / IRQ / BRK -------------------------------------------------------
; On entry A, X and Y are already pushed; the CPU frame (P, PCL, PCH) is
; above them. The B flag in the saved P tells BRK from a hardware IRQ.
nmi:
irq:
        pha
        txa
        pha
        tya
        pha
        tsx
        lda     $0105,x         ; saved P
        and     #$10            ; B flag set -> BRK
        bne     @brk
        inc     irq_count
        jmp     int_exit
@brk:
        jmp     (brk_hook)

; Restore A/X/Y and return from interrupt. Every BRK hook must end here
; (or fall through to it) so the CPU frame is released correctly.
int_exit:
        pla
        tay
        pla
        tax
        pla
        rti

; Default BRK hook: complain on the console and resume after the BRK.
brk_default:
        lda     #<brk_msg
        ldx     #>brk_msg
        jsr     console_puts
        jmp     int_exit

.segment "RODATA"
banner:
        .byte   "webemu kernel 0.1 (6502)", NL, 0
brk_msg:
        .byte   "[brk]", NL, 0

; --- vectors ---------------------------------------------------------------
.segment "VECTORS"
        .addr   nmi             ; $FFFA NMI
        .addr   reset           ; $FFFC RESET
        .addr   irq             ; $FFFE IRQ/BRK

; --- padding: keeps the ROM image contiguous through the I/O page ----------
; The emulator maps its registers on top of $FF00-$FF0F when it reads them.
.segment "IOGAP"
        .res    $80, $00
