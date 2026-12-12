import re

import pytest
from systemrdl import RDLCompiler

from peakrdl_regblock import RegblockExporter
from peakrdl_regblock.cpuif.passthrough import PassthroughCpuif
from peakrdl_regblock.udps import ALL_UDPS

NEAR = """
    reg ctrl_t { field { sw=rw; hw=r; } f[32]=1; };
    ctrl_t ctrl[32] @ 0;
"""
FAR = """
    external mem { mementries=4096; memwidth=32; } table @ 0x20000;
"""


def export(tmp_path, components, **options):
    source = tmp_path / "regblock.rdl"
    source.write_text("addrmap top { default regwidth=32; " + components + "};", encoding="utf-8")
    compiler = RDLCompiler()
    for udp in ALL_UDPS:
        compiler.register_udp(udp)
    compiler.compile_file(str(source))
    RegblockExporter().export(
        compiler.elaborate(), str(tmp_path), cpuif_cls=PassthroughCpuif,
        retime_read_fanin=True, **options,
    )
    return (tmp_path / "top.sv").read_text(encoding="utf-8")


def bank_count(rtl):
    return int(re.search(r"readback_data_rt_c\[(\d+)\];", rtl).group(1))


@pytest.mark.parametrize(
    "far, width", [(False, None), (False, 24), (True, None), (True, 24)],
    ids=["near", "near-explicit", "far", "far-explicit"],
)
def test_distant_blocks_do_not_widen_register_banks(tmp_path, far, width):
    rtl = export(tmp_path, NEAR + (FAR if far else ""), address_width=width)
    assert bank_count(rtl) == 8
    assert "return addr[3:0];" in rtl
    assert "return addr[6:4];" in rtl
    if far or width:
        bus_high = (width or 18) - 1
        assert f"if(readback_addr_rt[{bus_high}:7] == '0)" in rtl
    assert ("if(readback_is_ext_block)" in rtl) == far


def test_discrete_external_and_nested_wide_array_extend_banked_address(tmp_path):
    rtl = export(tmp_path, """
        reg low_t { field { sw=rw; hw=r; } f[32]=1; };
        low_t ctrl @ 0;
        regfile {
            reg { regwidth=64; accesswidth=32; field { sw=r; hw=rw; } f[64]=2; }
                wide[2][2] @ 0;
        } nested[2] @ 0x40 += 0x40;
        external low_t discrete[2] @ 0xf8;
        reg { field { sw=w; hw=r; } f[32]=0; } wo @ 0x10000;
    """ + FAR)
    assert bank_count(rtl) == 8
    assert "return addr[7:5];" in rtl
    assert "if(readback_addr_rt[17:8] == '0)" in rtl


def test_nested_array_without_external_register_still_extends_address(tmp_path):
    rtl = export(tmp_path, """
        regfile {
            reg { regwidth=64; accesswidth=32; field { sw=r; hw=rw; } f[64]=2; }
                wide[2][2] @ 0;
        } nested[2] @ 0x40 += 0x40;
    """ + FAR)
    assert bank_count(rtl) == 8
    assert "return addr[7:5];" in rtl


def test_small_window_preserves_requested_read_stage(tmp_path):
    rtl = export(tmp_path, """
        reg { field { sw=rw; hw=r; } f[32]=1; } ctrl @ 0;
    """ + FAR)
    assert bank_count(rtl) == 2
    assert "return addr[3:3];" in rtl
    assert "if(readback_addr_rt[17:4] == '0)" in rtl
