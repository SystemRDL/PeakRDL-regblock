interface tlul_intf_driver #(
  parameter int unsigned DATA_WIDTH   = 32,
  parameter int unsigned ADDR_WIDTH   = 32,
  parameter int unsigned SIZE_WIDTH   = (DATA_WIDTH > 8) ? $clog2($clog2(DATA_WIDTH / 8) + 1) : 1,
  parameter int unsigned SOURCE_WIDTH = 1
) (
  input wire       clk,
  input wire       rst,
  tlul_intf.master m_tl
);
  timeunit 1ps;
  timeprecision 1ps;

  typedef enum logic [2:0] {
    PutFullData    = 3'd0,
    PutPartialData = 3'd1,
    Get            = 3'd4
  } a_opcode_e;

  typedef enum logic [2:0] {
    AccessAck     = 3'd0,
    AccessAckData = 3'd1
  } d_opcode_e;

  // Every request accesses the full bus width
  localparam logic [SIZE_WIDTH-1:0] FullSize = $clog2(DATA_WIDTH / 8);

  // Local copies of the interface signals, driven and sampled through the clocking block
  logic       a_valid;
  logic       a_ready;
  logic [2:0] a_opcode;
  logic [2:0] a_param;
  logic [SIZE_WIDTH-1:0]   a_size;
  logic [SOURCE_WIDTH-1:0] a_source;
  logic [ADDR_WIDTH-1:0]   a_address;
  logic [DATA_WIDTH/8-1:0] a_mask;
  logic [DATA_WIDTH-1:0]   a_data;
  logic       a_corrupt;
  logic       d_valid;
  logic       d_ready;
  logic [2:0] d_opcode;
  logic [1:0] d_param;
  logic [SIZE_WIDTH-1:0]   d_size;
  logic [SOURCE_WIDTH-1:0] d_source;
  logic d_denied;
  logic [DATA_WIDTH-1:0] d_data;
  logic d_corrupt;

  assign m_tl.a_valid   = a_valid;
  assign a_ready        = m_tl.a_ready;
  assign m_tl.a_opcode  = a_opcode;
  assign m_tl.a_param   = a_param;
  assign m_tl.a_size    = a_size;
  assign m_tl.a_source  = a_source;
  assign m_tl.a_address = a_address;
  assign m_tl.a_mask    = a_mask;
  assign m_tl.a_data    = a_data;
  assign m_tl.a_corrupt = a_corrupt;
  assign d_valid        = m_tl.d_valid;
  assign m_tl.d_ready   = d_ready;
  assign d_opcode       = m_tl.d_opcode;
  assign d_param        = m_tl.d_param;
  assign d_size         = m_tl.d_size;
  assign d_source       = m_tl.d_source;
  assign d_denied       = m_tl.d_denied;
  assign d_data         = m_tl.d_data;
  assign d_corrupt      = m_tl.d_corrupt;

  default clocking cb @(posedge clk);
    default input #1step output #1;
    output a_valid;
    input a_ready;
    output a_opcode;
    output a_param;
    output a_size;
    output a_source;
    output a_address;
    output a_mask;
    output a_data;
    output a_corrupt;
    input d_valid;
    inout d_ready;
    input d_opcode;
    input d_param;
    input d_size;
    input d_source;
    input d_denied;
    input d_data;
    input d_corrupt;
  endclocking

  typedef struct packed {
    logic denied;
    logic [DATA_WIDTH-1:0] data;
  } response_t;

  class request_t;
    logic [SOURCE_WIDTH-1:0] source;
    d_opcode_e            rsp_opcode;
    mailbox #(response_t) rsp_mbx = new();
  endclass

  // Serializes the A channel. Requests are answered in order.
  semaphore a_mutex;
  request_t pending[$];

  initial begin
    a_mutex = new(1);
    cb.a_valid   <= '0;
    cb.a_opcode  <= '0;
    cb.a_param   <= '0;
    cb.a_size    <= '0;
    cb.a_source  <= '0;
    cb.a_address <= '0;
    cb.a_mask    <= '0;
    cb.a_data    <= '0;
    cb.a_corrupt <= '0;
  end

  // Random backpressure on the D channel
  initial begin
    forever begin
      cb.d_ready <= $urandom_range(1, 0);
      @(cb);
    end
  end

  // Match each D response to the oldest pending request and check it
  initial begin
    forever begin
      request_t req;
      @(cb);
      if (!rst && (cb.d_valid === 1'b1) && (cb.d_ready === 1'b1)) begin
        assert (pending.size() != 0) else $fatal(1, "Unexpected D response");
        req = pending.pop_front();
        assert (cb.d_source == req.source)
          else $error("d_source is %0d. Expected %0d", cb.d_source, req.source);
        assert (cb.d_opcode == req.rsp_opcode)
          else $error("d_opcode is %0d. Expected %0d", cb.d_opcode, req.rsp_opcode);
        assert (cb.d_size == FullSize)
          else $error("d_size is %0d. Expected %0d", cb.d_size, FullSize);
        assert (cb.d_param == '0) else $error("d_param is %0d. Expected 0", cb.d_param);
        assert (!$isunknown(cb.d_denied)) else $error("Saw X on d_denied");
        // d_corrupt must accompany a denied AccessAckData, and is reserved on AccessAck
        assert (cb.d_corrupt == (cb.d_denied && (req.rsp_opcode == AccessAckData)))
          else $error("d_corrupt is %0d with d_denied %0d", cb.d_corrupt, cb.d_denied);
        req.rsp_mbx.put(response_t'{denied: cb.d_denied, data: cb.d_data});
      end
    end
  end

  initial begin
    forever begin
      @(cb);
      if (!rst) begin
        assert (!$isunknown(cb.a_ready)) else $error("Saw X on a_ready");
        assert (!$isunknown(cb.d_valid)) else $error("Saw X on d_valid");
      end
    end
  end

  // Send one request and wait for its response
  task automatic transfer(
    input  a_opcode_e             opcode,
    input  logic [ADDR_WIDTH-1:0] addr,
    input  logic [DATA_WIDTH-1:0] data,
    input  logic [DATA_WIDTH/8-1:0] mask,
    output response_t rsp
  );
    request_t req;
    req            = new();
    req.source     = $urandom();
    req.rsp_opcode = (opcode == Get) ? AccessAckData : AccessAck;

    a_mutex.get();
    ##0;
    cb.a_valid   <= '1;
    cb.a_opcode  <= opcode;
    cb.a_size    <= FullSize;
    cb.a_source  <= req.source;
    cb.a_address <= addr;
    cb.a_mask    <= mask;
    cb.a_data    <= data;
    @(cb);
    while (cb.a_ready !== 1'b1) begin
      @(cb);
    end
    cb.a_valid <= '0;
    pending.push_back(req);
    a_mutex.put();

    req.rsp_mbx.get(rsp);
  endtask

  task automatic write(
    logic [ADDR_WIDTH-1:0]   addr,
    logic [DATA_WIDTH-1:0]   data,
    logic [DATA_WIDTH/8-1:0] strb = '1,
    logic expects_err = 1'b0
  );
    response_t rsp;
    transfer((&strb) ? PutFullData : PutPartialData, addr, data, strb, rsp);
    assert (rsp.denied == expects_err)
      else $error("Write to 0x%0x returned d_denied %0d. Expected %0d", addr, rsp.denied,
                  expects_err);
  endtask

  task automatic read(
    logic [ADDR_WIDTH-1:0]        addr,
    output logic [DATA_WIDTH-1:0] data,
    input  logic expects_err = 1'b0
  );
    response_t rsp;
    transfer(Get, addr, '0, '1, rsp);
    assert (rsp.denied == expects_err)
      else $error("Read from 0x%0x returned d_denied %0d. Expected %0d", addr, rsp.denied,
                  expects_err);
    assert (!$isunknown(rsp.data)) else $error("Read from 0x%0x returned X's on d_data", addr);
    data = rsp.data;
  endtask

  task automatic assert_read(
    logic [ADDR_WIDTH-1:0] addr,
    logic [DATA_WIDTH-1:0] expected_data,
    logic [DATA_WIDTH-1:0] mask        = '1,
    input logic            expects_err = 1'b0
  );
    logic [DATA_WIDTH-1:0] data;
    read(addr, data, expects_err);
    data &= mask;
    assert (data == expected_data)
      else $error("Read from 0x%0x returned 0x%0x. Expected 0x%0x", addr, data, expected_data);
  endtask

endinterface
