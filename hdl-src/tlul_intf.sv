// TileLink Uncached Lightweight (TL-UL) interface
// Signal names follow the TileLink 1.8.1 specification
interface tlul_intf #(
  parameter int unsigned DATA_WIDTH   = 32,
  parameter int unsigned ADDR_WIDTH   = 32,
  // Wide enough to encode the largest legal TL-UL transfer, the full bus width
  parameter int unsigned SIZE_WIDTH   = (DATA_WIDTH > 8) ? $clog2($clog2(DATA_WIDTH / 8) + 1) : 1,
  parameter int unsigned SOURCE_WIDTH = 1,
  parameter int unsigned SINK_WIDTH   = 1
);
  // A Channel
  logic       a_valid;
  logic       a_ready;
  logic [2:0] a_opcode;
  logic [2:0] a_param;

  logic [SIZE_WIDTH-1:0]   a_size;
  logic [SOURCE_WIDTH-1:0] a_source;

  logic [ADDR_WIDTH-1:0]   a_address;
  logic [DATA_WIDTH/8-1:0] a_mask;
  logic [DATA_WIDTH-1:0]   a_data;

  logic a_corrupt;

  // D Channel
  logic       d_valid;
  logic       d_ready;
  logic [2:0] d_opcode;
  logic [1:0] d_param;

  logic [SIZE_WIDTH-1:0]   d_size;
  logic [SOURCE_WIDTH-1:0] d_source;
  logic [SINK_WIDTH-1:0]   d_sink;

  logic [DATA_WIDTH-1:0] d_data;

  logic d_denied;
  logic d_corrupt;

  modport master (
    output a_valid,
    input  a_ready,
    output a_opcode,
    output a_param,
    output a_size,
    output a_source,
    output a_address,
    output a_mask,
    output a_data,
    output a_corrupt,
    input  d_valid,
    output d_ready,
    input  d_opcode,
    input  d_param,
    input  d_size,
    input  d_source,
    input  d_sink,
    input  d_denied,
    input  d_data,
    input  d_corrupt
  );

  modport slave (
    input  a_valid,
    output a_ready,
    input  a_opcode,
    input  a_param,
    input  a_size,
    input  a_source,
    input  a_address,
    input  a_mask,
    input  a_data,
    input  a_corrupt,
    output d_valid,
    input  d_ready,
    output d_opcode,
    output d_param,
    output d_size,
    output d_source,
    output d_sink,
    output d_denied,
    output d_data,
    output d_corrupt
  );
endinterface
