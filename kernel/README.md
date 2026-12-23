# webemu kernel

A tiny kernel for the 6502 that will run inside the browser emulator. It only
talks to the outside world through a memory mapped I/O page; the emulator
side of that interface is specified in [`../CONTRACT.md`](../CONTRACT.md).

## Building

Needs `ca65` / `ld65` from [cc65](https://cc65.github.io/).

```sh
make            # -> kernel.bin (flat 32 KiB ROM image, $8000-$FFFF)
make clean
```

`kernel.map` lists every symbol and its address.

## Memory map

| Range            | Size     | What                                    |
|------------------|----------|-----------------------------------------|
| `$0000-$00FF`    | 256 B    | zero page: kernel scratch, `$40-$FF` for user code |
| `$0100-$01FF`    | 256 B    | hardware stack                          |
| `$0200-$03FF`    | 512 B    | kernel RAM (shell buffer, BSS)          |
| `$0400-$7FFF`    | ~32 KiB  | heap, managed by `alloc.s`              |
| `$8000-$FEFF`    | ~32 KiB  | ROM: kernel code + strings              |
| `$FF00-$FF7F`    | 128 B    | I/O page + padding (emulator owned)     |
| `$FF80-$FFF9`    | 122 B    | syscall jump table                      |
| `$FFFA-$FFFF`    | 6 B      | NMI / RESET / IRQ-BRK vectors           |

`kernel.bin` is a raw image of `$8000-$FFFF`; map it as ROM in the emulator.
The 128 bytes at `$FF00-$FF7F` in the file are zeros - the emulator must
overlay its own registers on `$FF00-$FF0F`.

## I/O registers (emulator contract)

| Address   | R/W | Meaning                                                     |
|-----------|-----|-------------------------------------------------------------|
| `$FF00`   | R   | `CON_STATUS`: bit 7 = a received byte is waiting, bit 0 = the console is ready to accept a byte |
| `$FF01`   | R   | `CON_RX`: next input byte, reading it clears bit 7 of `CON_STATUS` |
| `$FF02`   | W   | `CON_TX`: byte to show on the screen                         |
| `$FF03`   | R   | `TICK_LO`: jiffy counter low byte, increments 60 times a second |
| `$FF04`   | R   | `TICK_HI`: jiffy counter high byte                           |
| `$FF05`   | R   | `RND_DATA`: a random byte                                    |
| `$FF06`   | W   | `HALT_REG`: writing any value stops the CPU (`halt` command, `SYS_EXIT`) |

All kernel console routines are blocking: they spin on the status bits, so the
emulator must set bit 0 whenever it is ready to take a byte (always, for a
browser text field) and raise bit 7 when the user types.

## Syscall table

Fixed entry points at `$FF80`, each one a `JMP` to kernel code. Arguments go
in `A`/`X` and in the zero page locations `sys_ptr` (`$30`) and `sys_len`
(`$32`), results come back in `A` (low byte) / `X` (high byte). All values are
little endian.

| Entry     | Name          | In                          | Out              |
|-----------|---------------|-----------------------------|------------------|
| `$FF80`   | `SYS_PUTC`    | `A` = character             | -                |
| `$FF83`   | `SYS_PUTS`    | `sys_ptr` -> NUL string     | -                |
| `$FF86`   | `SYS_GETC`    | -                           | `A` = character (blocks) |
| `$FF89`   | `SYS_PRINTH`  | `A`/`X` = value             | prints 4 hex digits |
| `$FF8C`   | `SYS_TICKS`   | -                           | `A`/`X` = jiffies |
| `$FF8F`   | `SYS_ALLOC`   | `sys_len` = size            | `A`/`X` = pointer, `$0000` on failure |
| `$FF92`   | `SYS_FREE`    | `sys_ptr` = pointer         | -                |
| `$FF95`   | `SYS_EXIT`    | -                           | stops the machine |
| `$FF98`   | `SYS_PEEK`    | `sys_ptr` = address         | `A` = byte       |
| `$FF9B`   | `SYS_POKE`    | `sys_ptr` = address, `sys_len` low byte = value | - |

Example (6502):

```asm
        lda     #<msg
        sta     sys_ptr
        lda     #>msg
        sta     sys_ptr+1
        jmp     $FF83           ; SYS_PUTS
msg:    .byte   "hello", 0
```

## Interrupts

* `RESET` ($FFFC) - clears the decimal flag, sets up the stack, initialises
  the console and the allocator, prints the banner and enters the shell.
* `IRQ` ($FFFE) - increments `irq_count` (`$0200`) and returns.
* `NMI` ($FFFA) - same path as IRQ.
* `BRK` - the kernel looks at the saved B flag, and calls the vector in
  `brk_hook` (`$0201`). The default hook prints `[brk]`. A custom hook must
  end with `jmp int_exit` so `A`, `X`, `Y` and the interrupt frame are
  restored correctly.

## Shell

```
> help
> echo hello world
> peek 1f00
> poke 1f00 ff
> mem 400 40
> ticks
> alloc 100
> free 400
> info
> halt
```

Numbers are plain hexadecimal (`1f00`, no `$` prefix). Input echoes back,
backspace/delete erase, `^C` cancels the line, `CR` or `LF` executes it.

## Files

| File          | Contents                                            |
|---------------|-----------------------------------------------------|
| `memory.inc`  | memory map, I/O registers, zero page layout         |
| `kernel.s`    | reset, NMI/IRQ/BRK handling, vectors                |
| `console.s`   | blocking console driver, hex printing               |
| `shell.s`     | line editor and the monitor commands                |
| `alloc.s`     | first-fit heap allocator with coalescing            |
| `syscall.s`   | the `$FF80` jump table                              |
| `kernel.cfg`  | ld65 layout                                         |
