#!/bin/zsh
set -e
HERE=${0:a:h}
if [[ -z $RTLDIR ]]; then
  if [[ -d $HERE/rtl ]]; then RTLDIR=rtl; else RTLDIR=.; fi
fi
cd "$HERE/$RTLDIR"

if [[ -f mem.txt ]]; then MEM=mem.txt
elif [[ -f ../ECE395-main/mem.txt ]]; then MEM=../ECE395-main/mem.txt
else echo "mem.txt not found"; exit 1; fi

COMMON="por.sv pulse_sync.sv lfsr.sv lfsr_array.sv tanh_lut.sv coupling_mem.sv \
        field_unit.sv pbit_unit.sv pbit_array.sv anneal_ctrl.sv energy.sv \
        spi_slave.sv ising_top.sv"

ALL="lfsr_tb spi_slave_tb field_tb energy_tb sudoku_tb"
TBS=${@:-${=ALL}}

OUT=$HERE/build/sim
mkdir -p $OUT
rc=0

for TB in ${=TBS}; do
    printf '=== %s\n' $TB
    if ! iverilog -g2012 -o $OUT/$TB -s $TB ${=COMMON} ${TB}.sv 2> $OUT/$TB.clog; then
        grep -v "constant selects" $OUT/$TB.clog | head -20
        echo "$TB COMPILE FAILED"
        rc=1
        continue
    fi
    if $OUT/$TB +mem=$MEM > $OUT/$TB.log 2>&1 && grep -q "ALL CHECKS PASSED" $OUT/$TB.log; then
        echo "$TB PASS"
    else
        tail -20 $OUT/$TB.log
        echo "$TB FAIL"
        rc=1
    fi
done

exit $rc
