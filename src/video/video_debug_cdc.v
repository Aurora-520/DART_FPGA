module video_debug_cdc (
    input  wire        clk_pixel,
    input  wire        resetn,
    input  wire        test_mode_async,
    input  wire [9:0]  max_line_cnt_async,
    input  wire [11:0] max_pixel_cnt_async,
    output reg         test_mode,
    output reg  [9:0]  max_line_cnt,
    output reg  [11:0] max_pixel_cnt
);

reg test_mode_meta;
reg [9:0] max_line_cnt_meta;
reg [11:0] max_pixel_cnt_meta;

always @(posedge clk_pixel or negedge resetn) begin
    if (!resetn) begin
        test_mode_meta <= 1'b0;
        test_mode <= 1'b0;
        max_line_cnt_meta <= 10'd0;
        max_line_cnt <= 10'd0;
        max_pixel_cnt_meta <= 12'd0;
        max_pixel_cnt <= 12'd0;
    end else begin
        test_mode_meta <= test_mode_async;
        test_mode <= test_mode_meta;
        max_line_cnt_meta <= max_line_cnt_async;
        max_line_cnt <= max_line_cnt_meta;
        max_pixel_cnt_meta <= max_pixel_cnt_async;
        max_pixel_cnt <= max_pixel_cnt_meta;
    end
end

endmodule