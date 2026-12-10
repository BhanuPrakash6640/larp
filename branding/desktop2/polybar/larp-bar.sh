#!/bin/bash
# LARP top-bar status: project, python, compute device
STATE="$HOME/.larp/state"
get() { grep -m1 "^$1=" "$STATE" 2>/dev/null | cut -d= -f2-; }
proj=$(get PROJECT)
py=$(python3 -V 2>/dev/null | cut -d' ' -f2)
if command -v nvidia-smi >/dev/null 2>&1; then dev="GPU"; else dev="CPU"; fi
A="%{F#7c6cff}"; D="%{F#8a92a6}"; O="%{F-}"
out="${A}${O} ${proj:-no project}"      # project
out="$out   ${A}${O} py$py"             # python
out="$out   ${A}${O} $dev"              # device
echo -e "$out"
