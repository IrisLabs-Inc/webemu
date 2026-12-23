; ---------------------------------------------------------------------------
; shell.s -- a tiny line oriented monitor shell
;
; Commands: help echo peek poke mem ticks alloc free info halt
; Numbers are hexadecimal ("1f", "$1f" is not accepted, use 1f).
; ---------------------------------------------------------------------------
.include "memory.inc"

.export shell_run

.import console_putc, console_puts, console_getc, print_hex8, print_hex16
.import alloc, free

.segment "BSS"
sh_line: .res SH_LINE_MAX
sh_len:  .res 1

.segment "CODE"

; --- main loop -------------------------------------------------------------
shell_run:
@prompt:
        lda     #<prompt_str
        ldx     #>prompt_str
        jsr     console_puts
        jsr     read_line
        jsr     exec_line
        jmp     @prompt

; --- read_line: fill sh_line, echo the input, handle erase and ^C ----------
read_line:
        lda     #0
        sta     sh_len
@loop:
        jsr     console_getc
        cmp     #13             ; CR
        beq     @end
        cmp     #10             ; LF
        beq     @end
        cmp     #3              ; ^C
        beq     @cancel
        cmp     #8              ; backspace
        beq     @erase
        cmp     #127            ; delete
        beq     @erase
        cmp     #' '
        bcc     @loop           ; drop other control characters
        ldx     sh_len
        cpx     #SH_LINE_MAX-1
        bcs     @loop           ; line is full
        sta     sh_line,x
        inc     sh_len
        jsr     console_putc    ; echo
        jmp     @loop
@erase:
        lda     sh_len
        beq     @loop
        dec     sh_len
        lda     #8
        jsr     console_putc
        lda     #' '
        jsr     console_putc
        lda     #8
        jsr     console_putc
        jmp     @loop
@cancel:
        lda     #0
        sta     sh_len
        lda     #'^'
        jsr     console_putc
        lda     #'C'
        jsr     console_putc
@end:
        ldx     sh_len
        lda     #0
        sta     sh_line,x
        lda     #13
        jsr     console_putc
        lda     #10
        jsr     console_putc
        rts

; --- exec_line: split the line into command + arguments and dispatch -------
exec_line:
        lda     #<sh_line
        sta     sh_ptr
        lda     #>sh_line
        sta     sh_ptr+1
        jsr     skip_spaces
        ldy     #0
        lda     (sh_ptr),y
        beq     @empty          ; blank line
        lda     sh_ptr           ; remember where the command starts
        sta     sh_tok
        lda     sh_ptr+1
        sta     sh_tok+1
        ldy     #0
@scan:
        lda     (sh_ptr),y
        beq     @no_delim
        cmp     #' '
        beq     @delim
        iny
        cpy     #SH_LINE_MAX
        bcc     @scan
        lda     #0              ; run out of line: terminate the token
@no_delim:
        sta     (sh_ptr),y      ; (already 0 when it was the end of line)
        jmp     @dispatch
@delim:
        lda     #0
        sta     (sh_ptr),y      ; cut the command off from its arguments
        tya
        clc
        adc     #1
        clc
        adc     sh_ptr
        sta     sh_ptr
        bcc     :+
        inc     sh_ptr+1
:
        jsr     skip_spaces
@dispatch:
        ldx     #0
@entry:
        lda     cmd_table+1,x
        beq     @unknown        ; end of table
        sta     ptr1+1
        lda     cmd_table,x
        sta     ptr1
        jsr     streq
        beq     @found
        txa
        clc
        adc     #4
        tax
        bne     @entry
        jmp     @unknown
@found:
        lda     cmd_table+2,x
        sta     ptr2
        lda     cmd_table+3,x
        sta     ptr2+1
        jsr     @go             ; handlers return with RTS
        rts
@go:
        jmp     (ptr2)
@unknown:
        lda     #<unk_str
        ldx     #>unk_str
        jsr     console_puts
        lda     sh_tok
        ldx     sh_tok+1
        jsr     console_puts
        lda     #NL
        jsr     console_putc
@empty:
        rts

; --- streq: compare the token at sh_tok with the string at ptr1, Z=1 equal --
streq:
        ldy     #0
@loop:
        lda     (sh_tok),y
        cmp     (ptr1),y
        bne     @no
        cmp     #0
        beq     @yes
        iny
        bne     @loop
@no:    lda     #1
        rts
@yes:   lda     #0
        rts

; --- skip_spaces: move sh_ptr over spaces ---------------------------------
skip_spaces:
        ldy     #0
@loop:
        lda     (sh_ptr),y
        cmp     #' '
        bne     @adv
        iny
        bne     @loop
@adv:
        tya
        beq     @done
        clc
        adc     sh_ptr
        sta     sh_ptr
        bcc     @done
        inc     sh_ptr+1
@done:
        rts

; --- parse_hex: read up to 4 hex digits at sh_ptr -> A=low X=high ----------
; Carry set when there was no number. sh_ptr is advanced past it.
parse_hex:
        lda     #0
        sta     tmp0
        sta     tmp1
        sta     tmp2            ; digit count
        ldy     #0
@loop:
        lda     (sh_ptr),y
        jsr     hex_digit
        bcs     @done
        asl     tmp0            ; value = value * 16 + digit
        rol     tmp1
        asl     tmp0
        rol     tmp1
        asl     tmp0
        rol     tmp1
        asl     tmp0
        rol     tmp1
        clc
        adc     tmp0
        sta     tmp0
        bcc     :+
        inc     tmp1
:
        inc     tmp2
        iny
        cpy     #4
        bcc     @loop
@done:
        lda     tmp2
        beq     @err
        tya
        clc
        adc     sh_ptr
        sta     sh_ptr
        bcc     :+
        inc     sh_ptr+1
:
        jsr     skip_spaces
        lda     tmp0
        ldx     tmp1
        clc
        rts
@err:   sec
        rts

; --- hex_digit: A = ascii hex -> A = value, carry set when not a digit -----
hex_digit:
        cmp     #'0'
        bcc     @bad
        cmp     #'9'+1
        bcc     @num
        cmp     #'A'
        bcc     @bad
        cmp     #'F'+1
        bcc     @upper
        cmp     #'a'
        bcc     @bad
        cmp     #'f'+1
        bcs     @bad
        sec
        sbc     #'a'-10
        clc
        rts
@upper:
        sec
        sbc     #'A'-10
        clc
        rts
@num:
        sec
        sbc     #'0'
        clc
        rts
@bad:
        sec
        rts

; ---------------------------------------------------------------------------
; commands
; ---------------------------------------------------------------------------

cmd_help:
        lda     #<help_str
        ldx     #>help_str
        jmp     console_puts

cmd_info:
        lda     #<info_str
        ldx     #>info_str
        jmp     console_puts

cmd_echo:
        jsr     skip_spaces
        ldy     #0
@loop:
        lda     (sh_ptr),y
        beq     @done
        jsr     console_putc
        iny
        bne     @loop
@done:
        lda     #NL
        jmp     console_putc

cmd_peek:
        jsr     parse_hex
        bcs     @usage
        sta     ptr3
        stx     ptr3+1
        lda     ptr3
        ldx     ptr3+1
        jsr     print_hex16
        lda     #':'
        jsr     console_putc
        lda     #' '
        jsr     console_putc
        ldy     #0
        lda     (ptr3),y
        jsr     print_hex8
        lda     #NL
        jmp     console_putc
@usage:
        lda     #<peek_str
        ldx     #>peek_str
        jmp     console_puts

cmd_poke:
        jsr     parse_hex
        bcs     @usage
        sta     ptr3
        stx     ptr3+1
        jsr     parse_hex
        bcs     @usage
        ldy     #0
        sta     (ptr3),y
        rts
@usage:
        lda     #<poke_str
        ldx     #>poke_str
        jmp     console_puts

cmd_ticks:
        lda     #<ticks_str
        ldx     #>ticks_str
        jsr     console_puts
        lda     TICK_LO
        ldx     TICK_HI
        jsr     print_hex16
        lda     #NL
        jmp     console_putc

cmd_alloc:
        jsr     parse_hex
        bcs     @usage
        jsr     alloc
        sta     tmp0
        stx     tmp1
        txa
        ora     tmp0
        beq     @oom
        lda     #<ptr_str
        ldx     #>ptr_str
        jsr     console_puts
        lda     tmp0
        ldx     tmp1
        jsr     print_hex16
        lda     #NL
        jmp     console_putc
@oom:
        lda     #<oom_str
        ldx     #>oom_str
        jmp     console_puts
@usage:
        lda     #<alloc_str
        ldx     #>alloc_str
        jmp     console_puts

cmd_free:
        jsr     parse_hex
        bcs     @usage
        jsr     free
        rts
@usage:
        lda     #<free_str
        ldx     #>free_str
        jmp     console_puts

cmd_mem:
        jsr     parse_hex
        bcs     @noaddr
        sta     ptr3
        stx     ptr3+1
        jmp     @gotaddr
@noaddr:
        lda     #0
        sta     ptr3
        sta     ptr3+1
@gotaddr:
        jsr     parse_hex
        bcs     @nolen
        cpx     #0
        beq     @lenset
        lda     #$ff            ; more than a page: clamp
        jmp     @lenset
@nolen:
        lda     #$40            ; default: 64 bytes
@lenset:
        sta     tmp3            ; bytes left in the dump
@row:
        lda     ptr3
        ldx     ptr3+1
        jsr     print_hex16
        lda     #':'
        jsr     console_putc
        lda     #' '
        jsr     console_putc
        lda     tmp3
        cmp     #16
        bcc     :+
        lda     #16
:
        sta     tmp2            ; bytes in this row
        sta     con_tmp         ; row cursor
@hex:
        ldy     #0
        lda     (ptr3),y
        jsr     print_hex8
        lda     #' '
        jsr     console_putc
        inc     ptr3
        bne     :+
        inc     ptr3+1
:
        dec     tmp3
        dec     con_tmp
        bne     @hex
        ; pad the hex column so the ascii column lines up
        lda     #16
        sec
        sbc     tmp2
        sta     con_tmp
@pad:
        lda     con_tmp
        beq     @ascii
        lda     #' '
        jsr     console_putc
        jsr     console_putc
        jsr     console_putc
        dec     con_tmp
        jmp     @pad
@ascii:
        lda     ptr3           ; back up to the first byte of the row
        sec
        sbc     tmp2
        sta     ptr3
        bcs     :+
        dec     ptr3+1
:
        ldy     #0
@asc:
        cpy     tmp2
        bcs     @endrow
        lda     (ptr3),y
        cmp     #' '
        bcc     @dot
        cmp     #$7f
        bcs     @dot
        jmp     @print
@dot:
        lda     #'.'
@print:
        jsr     console_putc
        iny
        jmp     @asc
@endrow:
        lda     #NL
        jsr     console_putc
        lda     tmp3
        bne     @row
        rts

cmd_halt:
        lda     #<halt_str
        ldx     #>halt_str
        jsr     console_puts
        lda     #1
        sta     HALT_REG
@hang:  jmp     @hang

; ---------------------------------------------------------------------------
; data
; ---------------------------------------------------------------------------
.segment "RODATA"

prompt_str:     .byte   "> ", 0
unk_str:        .byte   "? ", 0
ptr_str:        .byte   " -> $", 0
oom_str:        .byte   "out of memory", NL, 0
ticks_str:      .byte   "ticks $", 0
peek_str:       .byte   "usage: peek <hexaddr>", NL, 0
poke_str:       .byte   "usage: poke <hexaddr> <hexval>", NL, 0
alloc_str:      .byte   "usage: alloc <hexsize>", NL, 0
free_str:       .byte   "usage: free <hexptr>", NL, 0
halt_str:       .byte   "system halted", NL, 0

help_str:
        .byte   "commands:", NL
        .byte   "  help              this list", NL
        .byte   "  echo <text>       print text", NL
        .byte   "  peek <addr>       show one byte", NL
        .byte   "  poke <addr> <val> write one byte", NL
        .byte   "  mem [addr] [len]  hex dump", NL
        .byte   "  ticks             show the jiffy counter", NL
        .byte   "  alloc <size>      allocate, prints the pointer", NL
        .byte   "  free <ptr>        release a block", NL
        .byte   "  info              memory map", NL
        .byte   "  halt              stop the emulator", NL
        .byte   0

info_str:
        .byte   "memory map:", NL
        .byte   "  $0000-$00ff  zero page", NL
        .byte   "  $0100-$01ff  stack", NL
        .byte   "  $0200-$03ff  kernel ram", NL
        .byte   "  $0400-$7fff  heap", NL
        .byte   "  $8000-$feff  rom (kernel)", NL
        .byte   "  $ff00-$ff0f  i/o (console, timer)", NL
        .byte   "  $ff80-$ff9b  syscall table", NL
        .byte   "  $fffa-$ffff  vectors", NL
        .byte   0

cmd_table:
        .addr   s_help, cmd_help
        .addr   s_echo, cmd_echo
        .addr   s_peek, cmd_peek
        .addr   s_poke, cmd_poke
        .addr   s_mem,  cmd_mem
        .addr   s_ticks, cmd_ticks
        .addr   s_alloc, cmd_alloc
        .addr   s_free, cmd_free
        .addr   s_info, cmd_info
        .addr   s_halt, cmd_halt
        .addr   0

s_help:  .byte   "help", 0
s_echo:  .byte   "echo", 0
s_peek:  .byte   "peek", 0
s_poke:  .byte   "poke", 0
s_mem:   .byte   "mem", 0
s_ticks: .byte   "ticks", 0
s_alloc: .byte   "alloc", 0
s_free:  .byte   "free", 0
s_info:  .byte   "info", 0
s_halt:  .byte   "halt", 0
