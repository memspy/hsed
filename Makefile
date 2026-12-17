
SHELL := /bin/sh
.DEFAULT_GOAL := all

ROOT       := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
DIST_DIR   ?= $(ROOT)/dist
GO         ?= go

HOST_ARCH  := $(shell uname -m)
ifeq ($(HOST_ARCH),x86_64)
DEFAULT_ARCH := amd64
else ifneq ($(filter $(HOST_ARCH),aarch64 arm64),)
DEFAULT_ARCH := arm64
else
$(error Unsupported host architecture: $(HOST_ARCH). Set ARCH=amd64 or ARCH=arm64)
endif

ARCH ?= $(DEFAULT_ARCH)

ifeq ($(ARCH),amd64)
GOARCH          := amd64
DEFAULT_BACKEND_CC := gcc
else ifeq ($(ARCH),arm64)
GOARCH := arm64
ifneq ($(filter $(HOST_ARCH),aarch64 arm64),)
DEFAULT_BACKEND_CC := gcc
else
DEFAULT_BACKEND_CC := aarch64-linux-gnu-gcc
endif
else
$(error Unsupported ARCH='$(ARCH)'. Use ARCH=amd64 or ARCH=arm64)
endif

BACKEND_CC ?= $(DEFAULT_BACKEND_CC)
PKG_VERSION := $(shell sed -n 's/^Version:[[:space:]]*//p' $(ROOT)/packaging/pkg-static/DEBIAN/control 2>/dev/null)
BACKEND_BUILD_DIR := build-$(ARCH)
HSEDD := $(DIST_DIR)/hsedd
HSED  := $(DIST_DIR)/hsed

BACKEND_INPUTS := $(wildcard $(ROOT)/backend/src/*.c $(ROOT)/backend/src/*.h) \
                  $(ROOT)/backend/Makefile
TUI_INPUTS := $(shell find $(ROOT)/tui -type f \( -name '*.go' -o -name 'go.mod' -o -name 'go.sum' \) 2>/dev/null)

.PHONY: all build binaries deb package test clean check-tools help

all: build

build: check-tools binaries

binaries: $(HSED) $(HSEDD)

check-tools:
	@command -v "$(GO)" >/dev/null 2>&1 || { echo "error: Go is required (go.mod requires Go 1.24.4+)" >&2; exit 1; }
	@command -v "$(BACKEND_CC)" >/dev/null 2>&1 || { echo "error: compiler '$(BACKEND_CC)' not found" >&2; exit 1; }
	@command -v make >/dev/null 2>&1 || { echo "error: make is required" >&2; exit 1; }

$(HSEDD): $(BACKEND_INPUTS)
	@mkdir -p "$(DIST_DIR)"
	$(MAKE) -C "$(ROOT)/backend" \
		CC="$(BACKEND_CC)" \
		BUILD_DIR="$(BACKEND_BUILD_DIR)" \
		BIN="$@" all

$(HSED): $(TUI_INPUTS)
	@mkdir -p "$(DIST_DIR)"
	cd "$(ROOT)/tui" && \
		GOOS=linux GOARCH="$(GOARCH)" CGO_ENABLED=0 \
		"$(GO)" build -trimpath -ldflags="-s -w" -o "$@" .

test:
	cd "$(ROOT)/tui" && "$(GO)" test ./...

deb package:
	@command -v dpkg-deb >/dev/null 2>&1 || { echo "error: dpkg-deb is required (install dpkg-dev)" >&2; exit 1; }
	@if [ "$(ARCH)" = arm64 ] && [ "$(HOST_ARCH)" != aarch64 ] && [ "$(HOST_ARCH)" != arm64 ]; then \
		command -v aarch64-linux-gnu-gcc >/dev/null 2>&1 || { echo "error: install gcc-aarch64-linux-gnu for an arm64 cross-build" >&2; exit 1; }; \
	fi
	cd "$(ROOT)" && sh packaging/build-deb.sh "$(ARCH)"

clean:
	rm -rf "$(DIST_DIR)" \
		"$(ROOT)/backend/build" \
		"$(ROOT)/backend/build-amd64" \
		"$(ROOT)/backend/build-arm64" \
		"$(ROOT)/backend/hsedd" \
		"$(ROOT)/backend/hsedd-arm64" \
		"$(ROOT)/tui/hsed" \
		"$(ROOT)/packaging/hsed_$(PKG_VERSION)_amd64" \
		"$(ROOT)/packaging/hsed_$(PKG_VERSION)_arm64"
	rm -f "$(ROOT)/packaging/hsed_$(PKG_VERSION)_amd64.deb" "$(ROOT)/packaging/hsed_$(PKG_VERSION)_arm64.deb"

help:
	@echo 'Targets:'
	@echo '  make                     Build hsed + hsedd for the host architecture'
	@echo '  make build ARCH=amd64    Build Linux amd64 binaries into dist/'
	@echo '  make build ARCH=arm64    Build Linux arm64 binaries into dist/'
	@echo '  make deb                 Build a .deb package for the selected ARCH'
	@echo '  make test                Run Go tests'
	@echo '  make clean               Remove generated build artifacts'
	@echo ''
	@echo 'Cross-build arm64 on amd64 requires gcc-aarch64-linux-gnu.'