#!/bin/zsh
set -e
HERE=${0:a:h}
clang -std=c11 -Wall -Wextra -Wconversion -fsyntax-only \
      -I "$HERE/../Core/Inc" -I "$HERE" \
      "$HERE/../Core/Src/"*.c
echo "host syntax check: clean"
