module tb;
  logic clk=0;
  always #5 clk=~clk;
  logic rst=1, req=0, wr=0;
  logic [17:0] addr=0;
  logic [31:0] wdata=0, rdata;
  logic rack, rerr, wack, werr, stall_wr, stall_rd;
  top_pkg::top__in_t hwif_in;
  top_pkg::top__out_t hwif_out;
  top dut(.clk(clk), .rst(rst), .s_cpuif_req(req), .s_cpuif_req_is_wr(wr),
    .s_cpuif_addr(addr), .s_cpuif_wr_data(wdata), .s_cpuif_wr_biten('1),
    .s_cpuif_req_stall_wr(stall_wr), .s_cpuif_req_stall_rd(stall_rd),
    .s_cpuif_rd_ack(rack), .s_cpuif_rd_err(rerr), .s_cpuif_rd_data(rdata),
    .s_cpuif_wr_ack(wack), .s_cpuif_wr_err(werr), .hwif_in(hwif_in), .hwif_out(hwif_out));
  always_ff @(posedge clk) begin
    hwif_in.table_.rd_ack <= !rst && hwif_out.table_.req && !hwif_out.table_.req_is_wr;
    hwif_in.table_.wr_ack <= 0;
    hwif_in.table_.rd_data <= 32'hface0000 | 32'(hwif_out.table_.addr);
  end
  task automatic check_read(input logic [17:0] a, input logic [31:0] expected);
    @(negedge clk);
    for (int wait_cycle=0; stall_rd && wait_cycle<5; wait_cycle++) @(negedge clk);
    if(stall_rd) $fatal(1, "read stall timeout on %h", a);
    req=1; wr=0; addr=a;
    @(posedge clk); #1;
    if (!rack) begin
      @(negedge clk); req=0;
      repeat (5) begin
        @(posedge clk); #1;
        if(rack) begin
          if (rerr || rdata !== expected) $fatal(1, "addr=%h expected=%h got=%h", a, expected, rdata);
          return;
        end
      end
      $fatal(1, "timeout at %h", a);
    end
    if (rerr || rdata !== expected) $fatal(1, "addr=%h expected=%h got=%h", a, expected, rdata);
    @(negedge clk); req=0;
  endtask
  initial begin
    repeat (3) @(negedge clk);
    rst=0;
    for (int i=0;i<32;i++) begin
      @(negedge clk);
      req=1; wr=1; addr=18'(4*i); wdata=32'h12340000 | 32'(i);
      @(posedge clk); #1;
      if (!wack || werr) $fatal(1, "write failed at %h",addr);
      @(negedge clk); req=0;
    end
    for (int i=31;i>=0;i--) check_read(18'(4*i),32'h12340000 | 32'(i));
    check_read(18'h00104,0);
    check_read(18'h10004,0);
    check_read(18'h20004,32'hface0004);
    check_read(18'h23ffc,32'hface3ffc);
    check_read(18'h24004,0);
    check_read(18'h00004,32'h12340001);
    $display("PASS 32 writes and 38 reads: all register banks, holed addresses, external range and return");
    $finish;
  end
  initial begin #10000; $fatal(1,"test timeout"); end
endmodule
