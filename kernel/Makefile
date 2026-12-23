# Builds the kernel into a flat ROM image ($8000-$FFFF).
#
#   make            -> kernel.bin (+ kernel.map)
#   make clean
#
# ca65/ld65 are used from PATH, or from CC65_HOME if set.

CC65_HOME ?= /tmp/opencode/cc65
CA65      ?= $(shell command -v ca65 2>/dev/null || echo $(CC65_HOME)/bin/ca65)
LD65      ?= $(shell command -v ld65 2>/dev/null || echo $(CC65_HOME)/bin/ld65)

SRCS = kernel.s console.s shell.s alloc.s syscall.s
OBJS = $(SRCS:.s=.o)

all: kernel.bin

%.o: %.s memory.inc
	$(CA65) -I . -g -o $@ $<

kernel.bin: $(OBJS) kernel.cfg
	$(LD65) -C kernel.cfg -o $@ -m kernel.map $(OBJS)
	@echo "kernel.bin: $$(stat -c%s kernel.bin) bytes"

clean:
	rm -f $(OBJS) kernel.bin kernel.map

.PHONY: all clean
