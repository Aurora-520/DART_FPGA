module Reset_Sync (
    input  wire clk,
    input  wire ext_reset,
    output wire resetn
);

reg [3:0] reset_cnt = 4'd0;
always @(posedge clk or negedge ext_reset) begin
    if (!ext_reset)
        reset_cnt <= 4'd0;
    else
        reset_cnt <= reset_cnt + !resetn;
end

assign resetn = &reset_cnt;

endmodule