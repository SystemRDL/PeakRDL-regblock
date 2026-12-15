from typing import List, Tuple

from ..base import CpuifBase
from ...utils import clog2

class TLUL_Cpuif(CpuifBase):
    template_path = "tlul_tmpl.sv"
    is_interface = True

    @property
    def port_declaration(self) -> str:
        return "tlul_intf.slave s_tl"

    def signal(self, name: str) -> str:
        return "s_tl." + name

    @property
    def size_width(self) -> int:
        """
        Default width of a_size/d_size: just wide enough to encode the largest
        legal TL-UL transfer, which is the full bus width.
        """
        return max(1, clog2(clog2(self.data_width_bytes) + 1))


class TLUL_Cpuif_flattened(TLUL_Cpuif):
    is_interface = False

    @property
    def port_declaration(self) -> str:
        aw = self.addr_width
        dw = self.data_width
        # Ports are grouped so that each group's columns line up.
        # Each port is (direction, type, name)
        groups: List[List[Tuple[str, str, str]]] = [
            # A Channel (request)
            [
                ("input wire", "", "a_valid"),
                ("output", "logic", "a_ready"),
                ("input wire", "", "a_corrupt"),
            ],
            [
                ("input wire", "[2:0]", "a_opcode"),
                ("input wire", "[2:0]", "a_param"),
            ],
            [
                ("input wire", "[SIZE_WIDTH-1:0]", "a_size"),
                ("input wire", "[SOURCE_WIDTH-1:0]", "a_source"),
            ],
            [
                ("input wire", f"[{aw-1}:0]", "a_address"),
                ("input wire", f"[{dw//8-1}:0]", "a_mask"),
                ("input wire", f"[{dw-1}:0]", "a_data"),
            ],
            # D Channel (response)
            [
                ("output", "logic", "d_valid"),
                ("input wire", "", "d_ready"),
                ("output", "logic", "d_denied"),
                ("output", "logic", "d_corrupt"),
            ],
            [
                ("output", "logic [2:0]", "d_opcode"),
                ("output", "logic [1:0]", "d_param"),
            ],
            [
                ("output", "logic [SIZE_WIDTH-1:0]", "d_size"),
                ("output", "logic [SOURCE_WIDTH-1:0]", "d_source"),
                ("output", "logic [SINK_WIDTH-1:0]", "d_sink"),
            ],
            [
                ("output", f"logic [{dw-1}:0]", "d_data"),
            ],
        ]

        group_strs = []
        for group in groups:
            dir_w = max(len(p[0]) for p in group)
            type_w = max(len(p[1]) for p in group)
            lines = []
            for direction, type_str, name in group:
                line = direction.ljust(dir_w) + " "
                if type_w:
                    line += type_str.ljust(type_w) + " "
                lines.append(line + self.signal(name))
            group_strs.append(",\n".join(lines))
        return ",\n\n".join(group_strs)

    def signal(self, name: str) -> str:
        return "s_tl_" + name

    @property
    def parameters(self) -> List[str]:
        return [
            f"parameter int unsigned SIZE_WIDTH   = {self.size_width}",
            "parameter int unsigned SOURCE_WIDTH = 1",
            "parameter int unsigned SINK_WIDTH   = 1",
        ]
