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
{%- set lane_bits = clog2(cpuif.data_width_bytes) -%}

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
assign tl_a_is_get = ({{cpuif.signal("a_opcode")}} == TlGet);
assign tl_a_is_put = ({{cpuif.signal("a_opcode")}} == TlPutFullData) || ({{cpuif.signal("a_opcode")}} == TlPutPartialData);

// Request legality. TL-UL requires a_size to fit the bus and a_address to be aligned to it.
// a_mask must cover exactly the byte lanes a_size and a_address name, except a PutPartialData's,
// which must only stay within them.
logic [{{cpuif.data_width_bytes-1}}:0] tl_a_lanes; // Byte lanes named by a_size and a_address
logic tl_a_size_ok;
logic tl_a_aligned;
logic tl_a_mask_ok;
logic tl_a_is_legal;
{%- if cpuif.data_width_bytes == 1 %}
assign tl_a_lanes   = 1'b1;
assign tl_a_size_ok = ({{cpuif.signal("a_size")}} == '0);
assign tl_a_aligned = 1'b1;
{%- else %}
always_comb begin
    for (int i = 0; i < {{cpuif.data_width_bytes}}; i++) begin
        tl_a_lanes[i] = ({{lane_bits}}'(i) >> {{cpuif.signal("a_size")}}) == ({{cpuif.signal("a_address")}}[{{lane_bits-1}}:0] >> {{cpuif.signal("a_size")}});
    end
end
assign tl_a_size_ok = ({{cpuif.signal("a_size")}} <= {{lane_bits}});
assign tl_a_aligned = ({{cpuif.signal("a_address")}}[{{lane_bits-1}}:0] & ~({ {{-lane_bits}}{1'b1}} << {{cpuif.signal("a_size")}})) == '0;
{%- endif %}
assign tl_a_mask_ok  = ({{cpuif.signal("a_opcode")}} == TlPutPartialData) ? (({{cpuif.signal("a_mask")}} & ~tl_a_lanes) == '0)
                                                              : ({{cpuif.signal("a_mask")}} == tl_a_lanes);
// a_param is reserved in TL-UL. A Put with corrupt data is not performed.
assign tl_a_is_legal = ({{cpuif.signal("a_param")}} == '0) && tl_a_size_ok && tl_a_aligned && tl_a_mask_ok &&
                       (tl_a_is_get || (tl_a_is_put && !{{cpuif.signal("a_corrupt")}}));

// Handshakes and events
logic tl_a_accept; // A channel handshake
logic tl_d_accept; // D channel handshake
logic tl_req_deny; // Accepted request is answered directly with a denied response
logic tl_rsp_ack;  // Register block completed the forwarded request
logic tl_rsp_load; // A D response becomes valid
assign tl_a_accept = {{cpuif.signal("a_valid")}} && {{cpuif.signal("a_ready")}};
assign tl_d_accept = {{cpuif.signal("d_valid")}} && {{cpuif.signal("d_ready")}};
assign tl_req_deny = tl_a_accept && !tl_a_is_legal;
assign tl_rsp_ack  = cpuif_rd_ack || cpuif_wr_ack;
assign tl_rsp_load = tl_req_deny || tl_rsp_ack;

// A legal request is forwarded to the register block in the cycle it is accepted
assign cpuif_req       = tl_a_accept && tl_a_is_legal;
assign cpuif_req_is_wr = tl_a_is_put;
{%- if cpuif.data_width_bytes == 1 %}
assign cpuif_addr      = {{cpuif.signal("a_address")}}[{{cpuif.addr_width-1}}:0];
{%- else %}
assign cpuif_addr      = { {{-cpuif.signal("a_address")}}[{{cpuif.addr_width-1}}:{{lane_bits}}], {{lane_bits}}'b0};
{%- endif %}
assign cpuif_wr_data   = {{cpuif.signal("a_data")}};
always_comb begin
    for (int i = 0; i < {{cpuif.data_width_bytes}}; i++) begin
        cpuif_wr_biten[i*8 +: 8] = {8{ {{-cpuif.signal("a_mask")}}[i]}};
    end
end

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
    end else begin
        tl_active_q    <= tl_active_d;
        tl_rsp_valid_q <= tl_rsp_valid_d;
    end
end

// Response fields, captured when a request is accepted
always_ff {{get_always_ff_event(cpuif.reset)}} begin
    if ({{get_resetsignal(cpuif.reset)}}) begin
        tl_rsp_is_read_q <= '0;
        tl_source_q      <= '0;
        tl_size_q        <= '0;
    end else if (tl_a_accept) begin
        tl_rsp_is_read_q <= tl_a_is_get;
        tl_source_q      <= {{cpuif.signal("a_source")}};
        tl_size_q        <= {{cpuif.signal("a_size")}};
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

// Only one transaction is handled at a time. A request is also held off while the register block
// stalls either kind, so that a_ready does not depend on a_opcode.
assign {{cpuif.signal("a_ready")}} = !tl_active_q && !cpuif_req_stall_rd && !cpuif_req_stall_wr;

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
