from ..base import CpuifTestMode

from peakrdl_regblock.cpuif.tlul import TLUL_Cpuif, TLUL_Cpuif_flattened

class TLUL(CpuifTestMode):
    cpuif_cls = TLUL_Cpuif
    rtl_files = [
        "../../../../hdl-src/tlul_intf.sv",
    ]
    tb_files = [
        "../../../../hdl-src/tlul_intf.sv",
        "tlul_intf_driver.sv",
    ]
    tb_template = "tb_inst.sv"

class FlatTLUL(TLUL):
    cpuif_cls = TLUL_Cpuif_flattened
    rtl_files = []
