#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

odinfmt -w -path:src
odin check src -vet -strict-style -vet-tabs -disallow-do
