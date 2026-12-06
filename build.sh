#!/bin/zsh
set -e
HERE=${0:a:h}
export PATH="$HOME/tools/oss-cad-suite/bin:$PATH"

TARGET=${1:?usage: build.sh ulx3s45|carrier45|carrier25}
NUM_PBITS=${NUM_PBITS:-16}
FIELD_LANES=${FIELD_LANES:-4}
if [[ -z $RTLDIR ]]; then
  if [[ -d $HERE/rtl ]]; then RTLDIR=rtl; else RTLDIR=.; fi
fi

COMMON="por.sv pulse_sync.sv lfsr.sv lfsr_array.sv tanh_lut.sv coupling_mem.sv \
        field_unit.sv pbit_unit.sv pbit_array.sv anneal_ctrl.sv energy.sv \
        spi_slave.sv ising_top.sv"

case $TARGET in
  ulx3s45)   TOP=ulx3s_top;   LPF=ulx3s_45f.lpf;   DEV=--45k; PKG=CABGA381; DEF_SPEED=6 ;;
  carrier45) TOP=carrier_top; LPF=carrier_45f.lpf; DEV=--45k; PKG=TQFP144;  DEF_SPEED=8 ;;
  carrier25) TOP=carrier_top; LPF=carrier_25f.lpf; DEV=--25k; PKG=TQFP144;  DEF_SPEED=8 ;;
  *) echo "unknown target: $TARGET"; exit 1 ;;
esac
SPEED=${SPEED:-$DEF_SPEED}
SRC="$COMMON ${TOP}.sv"

OUT=$HERE/build/${TARGET}_p${NUM_PBITS}_L${FIELD_LANES}
mkdir -p $OUT
cd "$HERE/$RTLDIR"

echo "=== $TARGET  NUM_PBITS=$NUM_PBITS FIELD_LANES=$FIELD_LANES  ${DEV#--} $PKG speed -$SPEED ==="

cat > $OUT/synth.ys <<YS
read_verilog -sv $SRC
chparam -set NUM_PBITS $NUM_PBITS -set FIELD_LANES $FIELD_LANES ising_top
hierarchy -top $TOP
synth_ecp5 -top $TOP -json "$OUT/${TOP}.json"
tee -o "$OUT/stat.txt" stat -top $TOP
YS
yosys -q -l "$OUT/synth.log" -s "$OUT/synth.ys"

nextpnr-ecp5 $DEV --package $PKG --speed $SPEED \
    --json "$OUT/${TOP}.json" --lpf $LPF \
    --textcfg "$OUT/${TOP}.config" --freq 25 \
    -l "$OUT/pnr.log" 2>/dev/null || { tail -25 "$OUT/pnr.log"; exit 1; }

ecppack --compress "$OUT/${TOP}.config" "$OUT/${TOP}.bit" 2>/dev/null || true

echo
sed -n '/Device utilisation/,/^Info: Placing/p' "$OUT/pnr.log" | grep -E "TRELLIS_COMB|TRELLIS_FF|MULT18X18D|DP16KD|TRELLIS_IO" || true
grep -E "Max frequency for clock.*glbnet" "$OUT/pnr.log" || true
[[ -f "$OUT/${TOP}.bit" ]] && echo "bitstream: $(du -h "$OUT/${TOP}.bit" | cut -f1)"
echo "logs: $OUT"
