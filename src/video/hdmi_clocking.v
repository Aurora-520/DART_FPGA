module hdmi_clocking (
    input  wire sys_clk,
    input  wire sys_rst_n,
    output wire clk_p5,
    output wire clk_pixel,
    output wire pll_lock,
    output wire resetn
);

Gowin_rPLL u_pll (
    .clkin(sys_clk),
    .clkout(clk_p5),
    .lock(pll_lock)
);

Gowin_CLKDIV u_div_5 (
    .clkout(clk_pixel),
    .hclkin(clk_p5),
    .resetn(pll_lock)
);

Reset_Sync u_hdmi_reset_sync (
    .resetn(resetn),
    .ext_reset(sys_rst_n & pll_lock),
    .clk(clk_pixel)
);

endmodule