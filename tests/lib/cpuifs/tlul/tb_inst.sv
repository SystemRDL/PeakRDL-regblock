{% sv_line_anchor %}
{%- set is_flat = type(cpuif).__name__.startswith("Flat") %}
{%- set source_width = 1 if is_flat else 4 %}
tlul_intf #(
    .DATA_WIDTH({{exporter.cpuif.data_width}}),
    .ADDR_WIDTH({{exporter.cpuif.addr_width}}),
    .SIZE_WIDTH({{exporter.cpuif.size_width}}),
    .SOURCE_WIDTH({{source_width}})
) s_tl();
tlul_intf_driver #(
    .DATA_WIDTH({{exporter.cpuif.data_width}}),
    .ADDR_WIDTH({{exporter.cpuif.addr_width}}),
    .SIZE_WIDTH({{exporter.cpuif.size_width}}),
    .SOURCE_WIDTH({{source_width}})
) cpuif (
    .clk(clk),
    .rst(rst),
    .m_tl(s_tl)
);
{% if is_flat %}
{% sv_line_anchor %}

wire s_tl_a_valid;
wire s_tl_a_ready;
wire [2:0] s_tl_a_opcode;
wire [2:0] s_tl_a_param;
wire [{{exporter.cpuif.size_width - 1}}:0] s_tl_a_size;
wire [0:0] s_tl_a_source;
wire [{{exporter.cpuif.addr_width - 1}}:0] s_tl_a_address;
wire [{{exporter.cpuif.data_width_bytes - 1}}:0] s_tl_a_mask;
wire [{{exporter.cpuif.data_width - 1}}:0] s_tl_a_data;
wire s_tl_a_corrupt;
wire s_tl_d_valid;
wire s_tl_d_ready;
wire [2:0] s_tl_d_opcode;
wire [1:0] s_tl_d_param;
wire [{{exporter.cpuif.size_width - 1}}:0] s_tl_d_size;
wire [0:0] s_tl_d_source;
wire [0:0] s_tl_d_sink;
wire s_tl_d_denied;
wire [{{exporter.cpuif.data_width - 1}}:0] s_tl_d_data;
wire s_tl_d_corrupt;
assign s_tl_a_valid = s_tl.a_valid;
assign s_tl.a_ready = s_tl_a_ready;
assign s_tl_a_opcode = s_tl.a_opcode;
assign s_tl_a_param = s_tl.a_param;
assign s_tl_a_size = s_tl.a_size;
assign s_tl_a_source = s_tl.a_source;
assign s_tl_a_address = s_tl.a_address;
assign s_tl_a_mask = s_tl.a_mask;
assign s_tl_a_data = s_tl.a_data;
assign s_tl_a_corrupt = s_tl.a_corrupt;
assign s_tl.d_valid = s_tl_d_valid;
assign s_tl_d_ready = s_tl.d_ready;
assign s_tl.d_opcode = s_tl_d_opcode;
assign s_tl.d_param = s_tl_d_param;
assign s_tl.d_size = s_tl_d_size;
assign s_tl.d_source = s_tl_d_source;
assign s_tl.d_sink = s_tl_d_sink;
assign s_tl.d_denied = s_tl_d_denied;
assign s_tl.d_data = s_tl_d_data;
assign s_tl.d_corrupt = s_tl_d_corrupt;
{% endif %}
