#!/bin/bash
# Build A2 with vasm (Devpac syntax) from WSL.  ./build.sh [debug]
#   -devpac  Devpac 3 compatibility (the original assembler)
#   -no-opt  keep every instruction the size the source gives, as Devpac did
set -e
cd "$(dirname "$0")"
export PATH=/opt/amiga/bin:$PATH
NDK=/opt/amiga/m68k-amigaos/ndk-include
DEF=""
[ "$1" = "debug" ] && DEF="-DDEBUG=1"
mkdir -p out
cd src
vasmm68k_mot -devpac -no-opt -m68020 -Fhunkexe -nosym -quiet $DEF -I../include -I$NDK -o ../out/A2 Main.s
ls -l ../out/A2
