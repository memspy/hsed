
    
  
CC      ?= gcc
CFLAGS  ?= -Wall -Wextra -Werror -O2 -D_GNU_SOURCE -std=gnu11
CPPFLAGS ?=
LDFLAGS ?= -pthread
LDLIBS  ?=

SRC_DIR   := src
BUILD_DIR ?= build
BIN       ?= hsedd

SRCS := $(sort $(wildcard $(SRC_DIR)/*.c))
OBJS := $(patsubst $(SRC_DIR)/%.c,$(BUILD_DIR)/%.o,$(SRCS))
DEPS := $(OBJS:.o=.d)

.PHONY: all clean install arm64 FORCE

all: $(BIN)

$(BIN): $(OBJS) FORCE
	$(CC) $(LDFLAGS) -o "$@" $(OBJS) $(LDLIBS)

$(BUILD_DIR)/%.o: $(SRC_DIR)/%.c | $(BUILD_DIR)
	$(CC) $(CPPFLAGS) $(CFLAGS) -MMD -MP -MF "$(@:.o=.d)" -c "$<" -o "$@"

$(BUILD_DIR):
	mkdir -p "$@"

-include $(DEPS)

FORCE:

clean:
	rm -rf "$(BUILD_DIR)" "$(BIN)"

arm64:
	$(MAKE) CC=aarch64-linux-gnu-gcc BUILD_DIR=build-arm64 BIN=hsedd-arm64 all

PREFIX  ?= /usr
UNITDIR ?= /etc/systemd/system
DESTDIR ?=

install: $(BIN)
	install -Dm755 "$(BIN)" "$(DESTDIR)$(PREFIX)/sbin/hsedd"
	install -Dm644 systemd/hsed.service "$(DESTDIR)$(UNITDIR)/hsed.service"
	@echo "Installed. Run: systemctl daemon-reload && systemctl enable --now hsed"

