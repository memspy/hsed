SHELL := /bin/sh
.DEFAULT_GOAL := all
.DELETE_ON_ERROR:

ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
DIST_DIR ?= $(ROOT)/dist
GO ?= go

HOST_OS := $(shell uname -s)
HOST_ARCH_RAW := $(shell uname -m)

ifeq ($(HOST_ARCH_RAW),x86_64)
HOST_ARCH := amd64
else ifneq ($(filter $(HOST_ARCH_RAW),aarch64 arm64),)
HOST_ARCH := arm64
else
HOST_ARCH := unknown
endif

DEFAULT_ARCH := $(if $(filter $(HOST_ARCH),amd64 arm64),$(HOST_ARCH),)
ARCH ?= $(DEFAULT_ARCH)
GOARCH := $(ARCH)

ifeq ($(ARCH),$(HOST_ARCH))
DEFAULT_BACKEND_CC := gcc
else ifeq ($(ARCH),amd64)
DEFAULT_BACKEND_CC := x86_64-linux-gnu-gcc
else ifeq ($(ARCH),arm64)
DEFAULT_BACKEND_CC := aarch64-linux-gnu-gcc
else
DEFAULT_BACKEND_CC := gcc
endif

BACKEND_CC ?= $(DEFAULT_BACKEND_CC)
BACKEND_BUILD_DIR := build-$(ARCH)
ARCH_DIST_DIR := $(DIST_DIR)/$(ARCH)
HSEDD := $(ARCH_DIST_DIR)/hsedd
HSED := $(ARCH_DIST_DIR)/hsed

PKG_VERSION := $(shell awk '$$1 == "Version:" { print $$2; exit }' "$(ROOT)/packaging/pkg-static/DEBIAN/control" 2>/dev/null)

.PHONY: all build binaries deb package test clean \
        check-arch check-platform check-go check-backend-tools check-dpkg-deb help FORCE

all: build

build: binaries

binaries: $(HSED) $(HSEDD)


$(HSED): FORCE | check-arch check-platform check-go
	@mkdir -p "$(ARCH_DIST_DIR)"
	cd "$(ROOT)/tui" && \
		GOOS=linux GOARCH="$(GOARCH)" CGO_ENABLED=0 \
		"$(GO)" build -trimpath -buildvcs=false -ldflags='-s -w' -o "$@" .


$(HSEDD): FORCE | check-arch check-platform check-backend-tools
	@mkdir -p "$(ARCH_DIST_DIR)"
	$(MAKE) -C "$(ROOT)/backend" \
		CC="$(BACKEND_CC)" \
		BUILD_DIR="$(BACKEND_BUILD_DIR)" \
		BIN="$@" all

FORCE:

check-arch:
	@case "$(ARCH)" in \
		amd64|arm64) ;; \
		*) echo "error: unsupported or unspecified ARCH='$(ARCH)'; use ARCH=amd64 or ARCH=arm64" >&2; exit 1 ;; \
	esac

check-platform:
	@test "$(HOST_OS)" = Linux || { \
		echo "error: Linux host required to build hsed binaries and Debian packages" >&2; \
		exit 1; \
	}

check-go:
	@command -v "$(GO)" >/dev/null 2>&1 || { \
		echo "error: Go is required (tui/go.mod requires Go 1.24.4+)" >&2; \
		exit 1; \
	}
	@"$(GO)" version >/dev/null

check-backend-tools:
	@command -v "$(BACKEND_CC)" >/dev/null 2>&1 || { \
		echo "error: C compiler '$(BACKEND_CC)' not found for ARCH=$(ARCH)" >&2; \
		exit 1; \
	}

check-dpkg-deb:
	@command -v dpkg-deb >/dev/null 2>&1 || { \
		echo "error: dpkg-deb is required (install dpkg-dev)" >&2; \
		exit 1; \
	}

deb: check-arch check-platform check-go check-backend-tools check-dpkg-deb
	GO="$(GO)" BACKEND_CC="$(BACKEND_CC)" DIST_DIR="$(DIST_DIR)" \
		sh "$(ROOT)/packaging/build-deb.sh" "$(ARCH)"

package: deb

test: check-go
	cd "$(ROOT)/tui" && "$(GO)" test ./...

clean:
	rm -rf "$(DIST_DIR)" \
		"$(ROOT)/backend/build" \
		"$(ROOT)/backend"/build-* \
		"$(ROOT)/backend/hsedd" \
		"$(ROOT)/backend"/hsedd-* \
		"$(ROOT)/tui/hsed" \
		"$(ROOT)/tui/hsed-static" \
		"$(ROOT)/tui"/*.test \
		"$(ROOT)/tui"/*.prof \
		"$(ROOT)/packaging"/hsed_*_amd64 \
		"$(ROOT)/packaging"/hsed_*_arm64
	rm -f "$(ROOT)/packaging"/hsed_*_amd64.deb \
		"$(ROOT)/packaging"/hsed_*_arm64.deb

help:
	@echo 'Targets:'
	@echo '  make                         Build hsed + hsedd for the host architecture'
	@echo '  make build ARCH=amd64        Build Linux amd64 binaries into dist/amd64/'
	@echo '  make build ARCH=arm64        Build Linux arm64 binaries into dist/arm64/'
	@echo '  make deb [ARCH=...]          Build a Debian package for the selected architecture'
	@echo '  make test                    Run Go tests'
	@echo '  make clean                   Remove generated build artifacts'
	@echo ''
	@echo 'Cross-build requires x86_64-linux-gnu-gcc or aarch64-linux-gnu-gcc.'