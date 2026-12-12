# Retimed readback window
The normal Python tests check the generated partition dimensions for
near and distant external blocks, an explicitly wider bus, a small
single-register case, nested/wide arrays, and discrete external registers.

The pass-through fixture also has an optional native test: write all 32
registers, read them in reverse order, read unmapped addresses and the
external memory, then return to an internal read. From the repository root,
with current Verilator (tested on 5.048) and the test dependencies installed:

```sh
work=$(mktemp -d)
pytest -q 'tests/test_read_fanin_aperture/testcase.py::test_distant_blocks_do_not_widen_register_banks[far]' \
  --basetemp="$work/generated"
generated=$(find "$work/generated" -name top.sv -print -quit)
verilator --binary --timing --assert --top-module tb -Wno-fatal \
  --Mdir "$work/obj" "$(dirname "$generated")/top_pkg.sv" "$generated" \
  tests/test_read_fanin_aperture/tb_native.sv
"$work/obj/Vtb"
```

The group counts are properties of the generated RTL, not synthesized
area or timing measurements.
