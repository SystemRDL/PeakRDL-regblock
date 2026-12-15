.. _cpuif_tlul:

TileLink Uncached Lightweight (TL-UL)
=====================================

Implements the register block using a
`TileLink <https://www.sifive.com/document-file/tilelink-spec-1.8.1>`_
TL-UL CPU interface. Signal names follow version 1.8.1 of the TileLink specification.

The TL-UL CPU interface comes in two i/o port flavors:

SystemVerilog Interface
    * Command line: ``--cpuif tl-ul``
    * Interface Definition: :download:`tlul_intf.sv <../../hdl-src/tlul_intf.sv>`
    * Class: :class:`peakrdl_regblock.cpuif.tlul.TLUL_Cpuif`

Flattened inputs/outputs
    Flattens the interface into discrete input and output ports.
    The widths of ``a_size``/``d_size``, ``a_source``/``d_source`` and ``d_sink``
    are set using the ``SIZE_WIDTH``, ``SOURCE_WIDTH`` (default 1) and
    ``SINK_WIDTH`` (default 1) module parameters. ``SIZE_WIDTH`` defaults to the
    smallest width that can encode a full-width transfer,
    ``max(1, clog2(log2(DATA_WIDTH/8) + 1))``, e.g. 2 bits for a 32-bit bus.

    * Command line: ``--cpuif tl-ul-flat``
    * Class: :class:`peakrdl_regblock.cpuif.tlul.TLUL_Cpuif_flattened`


Protocol Details
----------------

* Supported A-channel opcodes are ``Get``, ``PutFullData`` and ``PutPartialData``.
  ``a_mask`` is used as the write byte-enable.
* Reads always return the full bus word, regardless of ``a_size``. Bytes outside of
  ``a_mask`` are undefined, as permitted by the specification.
* ``d_source`` and ``d_size`` echo the request's ``a_source`` and ``a_size``.
  ``d_param`` and ``d_sink`` are always 0.
* Error responses are signaled using ``d_denied``. ``d_corrupt`` is also set on a
  denied ``AccessAckData``, as required by the specification.
* A request that breaks the TL-UL rules is not forwarded to the register block and is
  responded to with ``d_denied``: a non-zero ``a_param``, an opcode that is not legal in
  TL-UL, a ``Put`` with ``a_corrupt`` set, an ``a_size`` larger than the bus, an
  ``a_address`` not aligned to ``a_size``, or an ``a_mask`` that does not cover exactly
  the byte lanes named by ``a_size`` and ``a_address`` (for ``PutPartialData``, that
  sets a byte lane outside of them).
* Only one transaction is handled at a time. A request is forwarded to the register block
  in the cycle it is accepted, and its D-channel response is valid from the following
  cycle at the earliest. ``a_ready`` is deasserted from the cycle after a request is
  accepted until its D-channel response has been accepted, and while the register block
  stalls requests.

.. note::
    Older versions of the TileLink specification, as well as OpenTitan's TL-UL
    implementation, use a single ``d_error`` signal instead of ``d_denied``/``d_corrupt``.
    ``d_error`` is equivalent to ``d_denied``. OpenTitan's bus integrity
    (``a_user``/``d_user``) is not supported.
