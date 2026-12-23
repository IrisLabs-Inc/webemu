# webemu contract

This is the interface between the kernel (`kernel/`) and the 6502 emulator
(`emu/`). The kernel is already written against it; the emulator must provide
everything described here or the kernel will not boot.

Everything not listed here is implementation detail and free to change.

---

## 1. Machine

* CPU: NMOS 6502, 64 KiB flat address space, no banking, no MMU.
* `kernel/kernel.bin` is a raw 32768 byte image and is mapped as ROM at
  `$8000-$FFFF`.
* All other addresses are RAM, read/write.
* ROM is write protected: stores to `$8000-$FFFF` are ignored (except where
  the I/O page overlays it, see below).
* On reset the emulator fetches the RESET vector from `$FFFC/$FFFD` and
  starts executing there. The kernel sets up the stack (`SP = $FF`) and the
  flags itself, so the initial SP / D flag state does not matter.
* `kernel.bin` must be loaded before the first instruction fetch. No boot
  ROM, no zero page initialisation is required - the kernel clears what it
  needs.

## 2. Memory map

| Range          | Owner    | Notes                                        |
|----------------|----------|----------------------------------------------|
| `$0000-$00FF`  | kernel   | zero page, kernel scratch `$00-$3F`, user `$40-$FF` |
| `$0100-$01FF`  | kernel   | hardware stack                               |
| `$0200-$03FF`  | kernel   | kernel RAM (shell buffer, `irq_count` `$0200`, `brk_hook` `$0201`) |
| `$0400-$7FFF`  | kernel   | heap managed by `alloc.s`                    |
| `$8000-$FEFF`  | kernel   | ROM: code + rodata                           |
| `$FF00-$FF0F`  | emu      | I/O registers (overlayed on the ROM image)   |
| `$FF10-$FF7F`  | emu      | reserved, reads return the ROM byte (`$00`)  |
| `$FF80-$FFF9`  | kernel   | syscall jump table                           |
| `$FFFA-$FFFF`  | kernel   | NMI / RESET / IRQ-BRK vectors                |

The bytes `$FF00-$FF7F` inside `kernel.bin` are zeros. They exist only so the
image stays contiguous; on read the emulator returns its registers on top of
them.

## 3. I/O registers

All of `$FF00-$FF0F`. Unlisted offsets in `$FF07-$FF0F` are reserved and must
read as `$00` and ignore writes.

| Addr   | R/W | Name        | Meaning |
|--------|-----|-------------|---------|
| `$FF00` | R  | `CON_STATUS`| bit 7: a byte is waiting in `CON_RX`<br>bit 0: the console can accept a byte on `CON_TX`<br>all other bits read as 0 |
| `$FF01` | R  | `CON_RX`    | next input byte; reading it clears bit 7 of `CON_STATUS` |
| `$FF02` | W  | `CON_TX`    | byte to display; reads return `$00` |
| `$FF03` | R  | `TICK_LO`   | jiffy counter, low byte |
| `$FF04` | R  | `TICK_HI`   | jiffy counter, high byte |
| `$FF05` | R  | `RND_DATA`  | a random byte |
| `$FF06` | W  | `HALT_REG`  | any write stops the CPU; reads return `$00` |

### 3.1 Console

* The kernel **echoes its own input** - the emulator must not echo received
  characters, it only has to display what arrives on `CON_TX`.
* `CON_STATUS` bit 0 must be 1 whenever the emulator is ready to take a byte.
  For a browser text field this can simply always be 1; if you ever throttle
  output, drop it to 0 while a pending byte has not been consumed. The kernel
  busy-waits on it, so leaving it at 0 forever hangs the machine.
* `CON_STATUS` bit 7 is set when the user has typed a byte that has not been
  read yet, and cleared by reading `CON_RX`. Reading `CON_RX` when bit 7 is
  clear is undefined - return `$00`.
* Bytes are 8 bit, no translation. The kernel uses `$0A` (LF) for newlines and
  emits `$0D $0A` after each command line, so a terminal should treat `$0A`
  as "move to next line" (or both as newline).

### 3.2 Timer

* `TICK_LO`/`TICK_HI` form a little endian 16-bit counter that increments 60
  times per second of **emulated** time (independent of how fast the CPU
  instructions run).
* The update must happen atomically with respect to instruction execution
  (both bytes written between two instructions), otherwise the kernel's
  `LO`-then-`HI` read can tear.

### 3.3 Random

* `RND_DATA` returns an 8 bit value. Any PRNG is fine; the kernel only uses it
  for demos. Reading may advance the generator or not, that is unspecified.

### 3.4 Halt

* Any write to `$FF06` stops the CPU immediately, before the next
  instruction. The emulator should surface this state (stop the render loop,
  show "halted", offer a reset). It is used by the shell's `halt` command and
  by `SYS_EXIT`.
* A reset (reload vectors / restart the loop) must be able to start the
  machine again from `$FFFC`.

## 4. Interrupts

* `NMI` -> `$FFFA`, `RESET` -> `$FFFC`, `IRQ` and `BRK` -> `$FFFE`.
* The kernel runs with interrupts disabled (`SEI` at reset, never `CLI`), so
  the emulator does not have to deliver IRQ or NMI for the kernel to work.
  If it does, use normal 6502 timing: push PCH, PCL, P (with the B flag
  clear for IRQ/NMI), set I, then fetch the vector.
* `BRK` is a two byte instruction and must push P with the **B flag set** -
  the kernel's dispatcher relies on it to tell BRK apart from a hardware
  interrupt.
* The kernel's BRK handler calls the user vector at `$0201` (default prints
  `[brk]`) and resumes after the `BRK` instruction.

## 5. Syscall table

The emulator does not implement these - they are kernel code behind fixed
`JMP` entries, listed here because their addresses are part of the ABI and
should stay stable for user programs and for any debugger/disassembler
overlay.

| Entry     | Name         | In                            | Out                  |
|-----------|--------------|-------------------------------|----------------------|
| `$FF80`   | `SYS_PUTC`   | `A` = character               | -                    |
| `$FF83`   | `SYS_PUTS`   | `sys_ptr` (`$30`) -> string   | -                    |
| `$FF86`   | `SYS_GETC`   | -                             | `A` = character, blocks |
| `$FF89`   | `SYS_PRINTH` | `A`/`X` = value               | prints 4 hex digits  |
| `$FF8C`   | `SYS_TICKS`  | -                             | `A`/`X` = jiffies    |
| `$FF8F`   | `SYS_ALLOC`  | `sys_len` (`$32`) = size      | `A`/`X` = pointer, `$0000` = failure |
| `$FF92`   | `SYS_FREE`   | `sys_ptr` = pointer           | -                    |
| `$FF95`   | `SYS_EXIT`   | -                             | writes `HALT_REG`    |
| `$FF98`   | `SYS_PEEK`   | `sys_ptr` = address           | `A` = byte           |
| `$FF9B`   | `SYS_POKE`   | `sys_ptr` = address, `sys_len` low byte = value | - |

All multi-byte values are little endian, `A` carries the low byte and `X` the
high byte.

## 6. Smoke test

The emulator is done enough for the kernel when this session works:

```
webemu kernel 0.1 (6502)
> help
commands:
  help              this list
  ...
> peek 8000
8000: a2          ; LDX #$FF, the first byte of the reset handler
> ticks
ticks 01a4
> alloc 100
 -> 0404
> halt
system halted      <- emulator stops here
```

Anything else (missing banner, instant hang, garbage characters) means the
contract above is violated somewhere, start with `CON_STATUS` bit 0 and the
RESET vector.
