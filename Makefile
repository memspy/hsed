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