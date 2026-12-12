module ddr2test(
    input  wire clk100mhz,
    input  wire cpu_resetn,
    output wire uart_txd,
    input  wire uart_rxd,
    output wire [15:0] led,
    output wire [12:0] ddram_a,
    output wire [2:0]  ddram_ba,
    output wire ddram_ras_n, ddram_cas_n, ddram_we_n, ddram_cs_n,
    output wire [1:0] ddram_dm,
    inout  wire [15:0] ddram_dq,
    inout  wire [1:0] ddram_dqs_p, ddram_dqs_n,
    output wire ddram_clk_p, ddram_clk_n,
    output wire ddram_cke, ddram_odt
);
    wire init_done, init_error, pll_locked, user_clk, user_rst;
    reg [26:0] cnt = 0;
    litedram_core core(
        .clk(clk100mhz), .rst(~cpu_resetn),
        .ddram_a(ddram_a), .ddram_ba(ddram_ba), .ddram_ras_n(ddram_ras_n), .ddram_cas_n(ddram_cas_n),
        .ddram_we_n(ddram_we_n), .ddram_cs_n(ddram_cs_n), .ddram_dm(ddram_dm), .ddram_dq(ddram_dq),
        .ddram_dqs_p(ddram_dqs_p), .ddram_dqs_n(ddram_dqs_n), .ddram_clk_p(ddram_clk_p), .ddram_clk_n(ddram_clk_n),
        .ddram_cke(ddram_cke), .ddram_odt(ddram_odt), .ddram_reset_n(),
        .init_done(init_done), .init_error(init_error), .pll_locked(pll_locked),
        .uart_rx(uart_rxd), .uart_tx(uart_txd),
        .user_clk(user_clk), .user_rst(user_rst),
        .user_port_native_0_cmd_addr(24'd0), .user_port_native_0_cmd_valid(1'b0), .user_port_native_0_cmd_we(1'b0),
        .user_port_native_0_cmd_ready(),
        .user_port_native_0_rdata_ready(1'b1), .user_port_native_0_rdata_valid(), .user_port_native_0_rdata_data(),
        .user_port_native_0_wdata_data(64'd0), .user_port_native_0_wdata_valid(1'b0), .user_port_native_0_wdata_we(8'd0),
        .user_port_native_0_wdata_ready()
    );
    always @(posedge user_clk) cnt <= cnt + 1;
    assign led = {cnt[26], 12'd0, init_error, init_done, pll_locked};
endmodule
