# Out-of-tree build wrapper for the upstream mt7601u driver.
KDIR ?= /lib/modules/$(shell uname -r)/build
PWD := $(shell pwd)
BUILD_CC ?= gcc-15
obj-m += mt7601u.o
mt7601u-objs := core.o debugfs.o dma.o eeprom.o init.o mac.o main.o mcu.o phy.o trace.o tx.o usb.o util.o
ccflags-y += -I$(PWD)
# Tracepoint header (trace.h) lives in the module dir, not the kernel tree;
# point the define_trace.h include at $(src) so an out-of-tree build in any
# directory finds it (TRACE_INCLUDE_PATH is set to "." in trace.h).
CFLAGS_trace.o := -I$(src)

all:
	$(MAKE) -C $(KDIR) M=$(PWD) CC=$(BUILD_CC) modules

clean:
	$(MAKE) -C $(KDIR) M=$(PWD) clean
