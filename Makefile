.PHONY: all test lint

all: lint test

test:
	bats tests

lint:
	shellcheck bin/hidpi tests/stubs/*
