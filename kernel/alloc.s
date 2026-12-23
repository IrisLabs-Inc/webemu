; ---------------------------------------------------------------------------
; alloc.s -- tiny first-fit allocator with address ordered free list
;
; Layout of every block (free or used), little endian:
;
;   +0  size   total bytes of the block, header included
;   +2  next   address of the next block in the list, 0 = end of list
;   +4  ...    payload (what alloc() returns)
;
; The list is sorted by address, so neighbouring free blocks can be merged
; when a block is released.
; ---------------------------------------------------------------------------
.include "memory.inc"

.export alloc_init, alloc, free
.export heap_head

.segment "BSS"
heap_head: .res 2              ; address of the first block of the list

.segment "CODE"

; --- alloc_init: one block covering the whole heap -------------------------
alloc_init:
        lda     #<HEAP_START
        sta     heap_head
        sta     al_cur
        lda     #>HEAP_START
        sta     heap_head+1
        sta     al_cur+1
        lda     #<HEAP_END
        sec
        sbc     #<HEAP_START
        sta     tmp0
        lda     #>HEAP_END
        sbc     #>HEAP_START
        sta     tmp0+1
        ldy     #0
        lda     tmp0            ; size = HEAP_END - HEAP_START
        sta     (al_cur),y
        iny
        lda     tmp0+1
        sta     (al_cur),y
        iny
        lda     #0
        sta     (al_cur),y      ; next = 0
        iny
        sta     (al_cur),y
        rts

; --- alloc: A/X = payload size -> A/X = pointer, $0000 if out of memory ----
; tmp0/tmp1 hold the wanted block size (payload + 4 byte header),
; tmp2/tmp3 the size of a possible remainder after a split.
alloc:
        sta     sys_len
        stx     sys_len+1
        lda     sys_len
        clc
        adc     #4
        sta     tmp0
        lda     sys_len+1
        adc     #0
        sta     tmp0+1
        bne     :+
        jmp     @oom            ; wrapped around -> cannot be satisfied
:
        lda     heap_head
        sta     al_cur
        lda     heap_head+1
        sta     al_cur+1
        lda     #0
        sta     al_prev
        sta     al_prev+1
@walk:
        lda     al_cur
        ora     al_cur+1
        bne     :+
        jmp     @oom            ; end of list, no block was big enough
:
        ldy     #0
        lda     (al_cur),y
        sta     tmp4
        iny
        lda     (al_cur),y
        sta     tmp5            ; tmp4/tmp5 = block size
        ; big enough?
        cmp     tmp0+1
        bcc     @next
        bne     @found
        lda     tmp4
        cmp     tmp0
        bcc     @next
@found:
        ; split when at least 8 bytes would be left over
        lda     tmp4
        sec
        sbc     tmp0
        sta     tmp2
        lda     tmp5
        sbc     tmp0+1
        sta     tmp3
        bne     @split
        lda     tmp2
        cmp     #8
        bcs     @split
@take_whole:
        ; unlink the block and return it
        ldy     #2
        lda     (al_cur),y
        sta     al_next
        iny
        lda     (al_cur),y
        sta     al_next+1
        jsr     relink_prev
        jmp     @payload
@split:
        ; remainder starts right after the taken part
        lda     al_cur
        clc
        adc     tmp0
        sta     al_next
        lda     al_cur+1
        adc     tmp0+1
        sta     al_next+1
        ldy     #0
        lda     tmp2            ; remainder size
        sta     (al_next),y
        iny
        lda     tmp3
        sta     (al_next),y
        iny                     ; y = 2: copy the old next pointer
        lda     (al_cur),y
        pha
        iny
        lda     (al_cur),y
        sta     (al_next),y
        dey
        pla
        sta     (al_next),y
        ldy     #0              ; taken size
        lda     tmp0
        sta     (al_cur),y
        iny
        lda     tmp0+1
        sta     (al_cur),y
        iny                     ; taken -> remainder
        lda     al_next
        sta     (al_cur),y
        iny
        lda     al_next+1
        sta     (al_cur),y
        jsr     relink_prev     ; prev (or the head) now points at the remainder
@payload:
        lda     al_cur
        clc
        adc     #4
        sta     tmp4            ; low byte of the payload pointer
        lda     al_cur+1
        adc     #0
        tax                     ; X = high byte
        lda     tmp4            ; A = low byte
        rts
@next:
        ; previous = current, current = current->next
        lda     al_cur
        sta     al_prev
        lda     al_cur+1
        sta     al_prev+1
        ldy     #2
        lda     (al_cur),y
        sta     tmp4
        iny
        lda     (al_cur),y
        sta     al_cur+1
        lda     tmp4
        sta     al_cur
        jmp     @walk
@oom:
        lda     #0
        tax
        rts

; relink the previous block (or the list head) to al_next.
; al_prev == 0 means "no previous block".
relink_prev:
        lda     al_prev
        ora     al_prev+1
        beq     @head
        ldy     #2
        lda     al_next
        sta     (al_prev),y
        iny
        lda     al_next+1
        sta     (al_prev),y
        rts
@head:
        lda     al_next
        sta     heap_head
        lda     al_next+1
        sta     heap_head+1
        rts

; --- free: A/X = payload pointer (free(0) is a no-op) ----------------------
free:
        sta     al_cur
        stx     al_cur+1
        lda     al_cur
        ora     al_cur+1
        bne     :+
        rts                     ; free(0) is a no-op
:
        ; the header sits 4 bytes before the payload
        lda     al_cur
        sec
        sbc     #4
        sta     al_cur
        bcs     :+
        dec     al_cur+1
:
        ; walk to the insertion point: prev < block <= cur
        lda     #0
        sta     al_prev
        sta     al_prev+1
        lda     heap_head
        sta     al_next
        lda     heap_head+1
        sta     al_next+1
@find:
        lda     al_next
        ora     al_next+1
        beq     @insert         ; reached the end of the list
        lda     al_next+1
        cmp     al_cur+1
        bcc     @advance
        bne     @insert
        lda     al_next
        cmp     al_cur
        bcs     @insert
@advance:
        lda     al_next
        sta     al_prev
        lda     al_next+1
        sta     al_prev+1
        ldy     #2
        lda     (al_next),y
        sta     tmp4
        iny
        lda     (al_next),y
        sta     al_next+1
        lda     tmp4
        sta     al_next
        jmp     @find
@insert:
        ; block->next = cur
        ldy     #2
        lda     al_next
        sta     (al_cur),y
        iny
        lda     al_next+1
        sta     (al_cur),y
        ; prev->next = block, or the head moves
        lda     al_prev
        ora     al_prev+1
        beq     @new_head
        ldy     #2
        lda     al_cur
        sta     (al_prev),y
        iny
        lda     al_cur+1
        sta     (al_prev),y
        jmp     @merge_next
@new_head:
        lda     al_cur
        sta     heap_head
        lda     al_cur+1
        sta     heap_head+1
@merge_next:
        ; absorb the next block when it starts exactly where this one ends
        ldy     #2
        lda     (al_cur),y
        sta     al_next
        iny
        lda     (al_cur),y
        sta     al_next+1
        lda     al_next
        ora     al_next+1
        beq     @merge_prev
        ldy     #0
        lda     (al_cur),y
        clc
        adc     al_cur
        sta     tmp4
        iny
        lda     (al_cur),y
        adc     al_cur+1
        sta     tmp5
        lda     tmp4
        cmp     al_next
        bne     @merge_prev
        lda     tmp5
        cmp     al_next+1
        bne     @merge_prev
        ldy     #0              ; size += next->size
        lda     (al_cur),y
        clc
        adc     (al_next),y
        sta     tmp4
        iny
        lda     (al_cur),y
        adc     (al_next),y
        sta     (al_cur),y
        dey
        lda     tmp4
        sta     (al_cur),y
        ldy     #2              ; next = next->next
        lda     (al_next),y
        sta     (al_cur),y
        iny
        lda     (al_next),y
        sta     (al_cur),y
        jmp     @merge_prev
@merge_prev:
        ; absorb this block into the previous one when they are adjacent
        lda     al_prev
        ora     al_prev+1
        beq     @done
        ldy     #0
        lda     (al_prev),y
        clc
        adc     al_prev
        sta     tmp4
        iny
        lda     (al_prev),y
        adc     al_prev+1
        sta     tmp5
        lda     tmp4
        cmp     al_cur
        bne     @done
        lda     tmp5
        cmp     al_cur+1
        bne     @done
        ldy     #0              ; prev->size += size
        lda     (al_prev),y
        clc
        adc     (al_cur),y
        sta     tmp4
        iny
        lda     (al_prev),y
        adc     (al_cur),y
        sta     (al_prev),y
        dey
        lda     tmp4
        sta     (al_prev),y
        ldy     #2              ; prev->next = next
        lda     (al_cur),y
        sta     (al_prev),y
        iny
        lda     (al_cur),y
        sta     (al_prev),y
@done:
        rts
