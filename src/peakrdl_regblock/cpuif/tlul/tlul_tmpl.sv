{%- if cpuif.is_interface -%}
`ifndef SYNTHESIS
initial begin
    assert_bad_addr_width: assert ($bits({{cpuif.signal("a_address")}}) >= {{ds.package_name}}::{{ds.module_name.upper()}}_MIN_ADDR_WIDTH)
        else $error("Interface address width of %0d is too small. Shall be at least %0d bits",
                    $bits({{cpuif.signal("a_address")}}), {{ds.package_name}}::{{ds.module_name.upper()}}_MIN_ADDR_WIDTH);
    assert_bad_data_width: assert ($bits({{cpuif.signal("a_data")}}) == {{ds.package_name}}::{{ds.module_name.upper()}}_DATA_WIDTH)
        else $error("Interface data width of %0d is incorrect. Shall be %0d bits",
                    $bits({{cpuif.signal("a_data")}}), {{ds.package_name}}::{{ds.module_name.upper()}}_DATA_WIDTH);
end
`endif // SYNTHESIS

{% endif -%}

// TileLink opcodes
typedef enum logic [2:0] {
    TlPutFullData    = 3'd0,
    TlPutPartialData = 3'd1,
    TlGet            = 3'd4
} tl_a_opcode_e;

typedef enum logic [2:0] {
    TlAccessAck     = 3'd0,
    TlAccessAckData = 3'd1
} tl_d_opcode_e;

// Registers
logic tl_active_q;    // A request was accepted and its D response is not yet complete
logic tl_rsp_valid_q; // D response is valid, waiting for d_ready
logic tl_rsp_is_read_q;
logic tl_rsp_denied_q;
logic [$bits({{cpuif.signal("d_data")}})-1:0]   tl_rsp_data_q;
logic [$bits({{cpuif.signal("d_source")}})-1:0] tl_source_q;
logic [$bits({{cpuif.signal("d_size")}})-1:0]   tl_size_q;

// Request decode
logic tl_a_is_get;
logic tl_a_is_put;
logic tl_a_is_legal;
assign tl_a_is_get   = ({{cpuif.signal("a_opcode")}} == TlGet);
assign tl_a_is_put   = ({{cpuif.signal("a_opcode")}} == TlPutFullData) || ({{cpuif.signal("a_opcode")}} == TlPutPartialData);
// a_param is reserved in TL-UL. A Put with corrupt data is not performed.
assign tl_a_is_legal = ({{cpuif.signal("a_param")}} == '0) &&
                       (tl_a_is_get || (tl_a_is_put && !{{cpuif.signal("a_corrupt")}}));

// Register block request fields
logic [$bits(cpuif_addr)-1:0]     tl_a_addr;
logic [$bits(cpuif_wr_biten)-1:0] tl_a_biten;
{%- if cpuif.data_width_bytes == 1 %}
assign tl_a_addr = {{cpuif.signal("a_address")}}[{{cpuif.addr_width-1}}:0];
{%- else %}
assign tl_a_addr = { {{-cpuif.signal("a_address")}}[{{cpuif.addr_width-1}}:{{clog2(cpuif.data_width_bytes)}}], {{clog2(cpuif.data_width_bytes)}}'b0};
{%- endif %}
always_comb begin
    for (int i = 0; i < {{cpuif.data_width_bytes}}; i++) begin
        tl_a_biten[i*8 +: 8] = {8{ {{-cpuif.signal("a_mask")}}[i]}};
    end
end

// Handshakes and events
logic tl_a_accept; // A channel handshake
logic tl_d_accept; // D channel handshake
logic tl_req_fwd;  // Accepted request is forwarded to the register block
logic tl_req_deny; // Accepted request is answered directly with a denied response
logic tl_rsp_ack;  // Register block completed the forwarded request
logic tl_rsp_load; // A D response becomes valid
assign tl_a_accept = {{cpuif.signal("a_valid")}} && {{cpuif.signal("a_ready")}};
assign tl_d_accept = {{cpuif.signal("d_valid")}} && {{cpuif.signal("d_ready")}};
assign tl_req_fwd  = tl_a_accept && tl_a_is_legal;
assign tl_req_deny = tl_a_accept && !tl_a_is_legal;
assign tl_rsp_ack  = cpuif_rd_ack || cpuif_wr_ack;
assign tl_rsp_load = tl_req_deny || tl_rsp_ack;

// Next state
logic tl_active_d;
logic tl_rsp_valid_d;
logic tl_rsp_denied_d;
logic [$bits({{cpuif.signal("d_data")}})-1:0] tl_rsp_data_d;
assign tl_active_d     = tl_a_accept || (tl_active_q && !tl_d_accept);
assign tl_rsp_valid_d  = tl_rsp_load || (tl_rsp_valid_q && !tl_d_accept);
assign tl_rsp_denied_d = tl_req_deny || cpuif_rd_err || cpuif_wr_err;
assign tl_rsp_data_d   = tl_rsp_ack ? cpuif_rd_data : '0;

// Transaction state
always_ff {{get_always_ff_event(cpuif.reset)}} begin
    if ({{get_resetsignal(cpuif.reset)}}) begin
        tl_active_q    <= '0;
        tl_rsp_valid_q <= '0;
        cpuif_req      <= '0;
    end else begin
        tl_active_q    <= tl_active_d;
        tl_rsp_valid_q <= tl_rsp_valid_d;
        cpuif_req      <= tl_req_fwd;
    end
end

// Request fields, captured when a request is accepted
always_ff {{get_always_ff_event(cpuif.reset)}} begin
    if ({{get_resetsignal(cpuif.reset)}}) begin
        tl_rsp_is_read_q <= '0;
        tl_source_q      <= '0;
        tl_size_q        <= '0;
        cpuif_req_is_wr  <= '0;
        cpuif_addr       <= '0;
        cpuif_wr_data    <= '0;
        cpuif_wr_biten   <= '0;
    end else if (tl_a_accept) begin
        tl_rsp_is_read_q <= tl_a_is_get;
        tl_source_q      <= {{cpuif.signal("a_source")}};
        tl_size_q        <= {{cpuif.signal("a_size")}};
        cpuif_req_is_wr  <= tl_a_is_put;
        cpuif_addr       <= tl_a_addr;
        cpuif_wr_data    <= {{cpuif.signal("a_data")}};
        cpuif_wr_biten   <= tl_a_biten;
    end
end

// Response fields, captured when a D response becomes valid
always_ff {{get_always_ff_event(cpuif.reset)}} begin
    if ({{get_resetsignal(cpuif.reset)}}) begin
        tl_rsp_denied_q <= '0;
        tl_rsp_data_q   <= '0;
    end else if (tl_rsp_load) begin
        tl_rsp_denied_q <= tl_rsp_denied_d;
        tl_rsp_data_q   <= tl_rsp_data_d;
    end
end

// Only one transaction is handled at a time
assign {{cpuif.signal("a_ready")}} = ~tl_active_q;

// D channel outputs, held stable while waiting for d_ready
assign {{cpuif.signal("d_valid")}}   = tl_rsp_valid_q;
assign {{cpuif.signal("d_opcode")}}  = tl_rsp_is_read_q ? TlAccessAckData : TlAccessAck;
assign {{cpuif.signal("d_param")}}   = '0;
assign {{cpuif.signal("d_size")}}    = tl_size_q;
assign {{cpuif.signal("d_source")}}  = tl_source_q;
assign {{cpuif.signal("d_sink")}}    = '0;
assign {{cpuif.signal("d_denied")}}  = tl_rsp_denied_q;
assign {{cpuif.signal("d_data")}}    = tl_rsp_data_q;
// d_corrupt must be set on a denied AccessAckData, and is reserved (0) on AccessAck
assign {{cpuif.signal("d_corrupt")}} = tl_rsp_denied_q && tl_rsp_is_read_q;
