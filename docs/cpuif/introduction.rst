Introduction
============

The CPU interface logic layer provides an abstraction between the
application-specific bus protocol and the internal register file logic.
When exporting a design, you can select from a variety of popular CPU interface
protocols. These are described in more detail in the pages that follow.


Bus Width
^^^^^^^^^
The CPU interface bus width is the widest register ``accesswidth`` encountered
in the regblock; contents of external components are not scanned. If no registers
are found, the bus width defaults to 32 bits.

Use ``--data-width N`` (``data_width=N`` in the Python API) to override this width,
for example to match external components. The width must be a power of two of
at least 8 bits and no narrower than any scanned register's ``accesswidth``.


Addressing
^^^^^^^^^^

The regblock exporter will always generate its address decoding logic using local
address offsets. The absolute address offset of your device shall be
handled by your system interconnect, and present addresses to the regblock that
only include the local offset.

For example, consider a fictional AXI4-Lite device that:

- Consumes 4 kB of address space (``0x000``-``0xFFF``).
- The device is instantiated in your system at global address range ``0x30_0000 - 0x50_0FFF``.
- After decoding transactions destined to the device, the system interconnect shall
  ensure that AxADDR values are presented to the device as relative addresses - within
  the range of ``0x000``-``0xFFF``.
- If care is taken to align the global address offset to the size of the device,
  creating a relative address is as simple as pruning down address bits.

By default, the bit-width of the address bus will be the minimum size to span the contents
of the register block. If needed, use ``--addr-width N`` (``address_width=N`` in the
Python API) to override the address width to a larger range.
