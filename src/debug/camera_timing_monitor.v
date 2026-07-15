module camera_timing_monitor #(
    parameter integer SYS_CLK_HZ = 27000000
) (
    input wire sys_clk,
    input wire sys_rst_n,
    input wire cam_pclk,
    input wire vsync_rose,
    input wire href_r,
    input wire href_prev,
    output reg [31:0] cam_pclk_hz,
    output reg [15:0] line_period_pclk,
    output reg [31:0] frame_period_pclk
);

reg [31:0] cam_count;
wire [31:0] cam_gray = cam_count ^ (cam_count >> 1);
reg [31:0] line_stamp;
reg [31:0] frame_stamp;
reg [15:0] line_period_cam;
reg [31:0] frame_period_cam;
reg line_seen;
reg frame_seen;
reg line_toggle;
reg frame_toggle;

wire href_rose = href_r && !href_prev;

always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        cam_count <= 32'd0;
        line_stamp <= 32'd0;
        frame_stamp <= 32'd0;
        line_period_cam <= 16'd0;
        frame_period_cam <= 32'd0;
        line_seen <= 1'b0;
        frame_seen <= 1'b0;
        line_toggle <= 1'b0;
        frame_toggle <= 1'b0;
    end else begin
        cam_count <= cam_count + 32'd1;
        if (href_rose) begin
            if (line_seen) begin
                line_period_cam <= cam_count[15:0] - line_stamp[15:0];
                line_toggle <= ~line_toggle;
            end
            line_stamp <= cam_count;
            line_seen <= 1'b1;
        end
        if (vsync_rose) begin
            if (frame_seen) begin
                frame_period_cam <= cam_count - frame_stamp;
                frame_toggle <= ~frame_toggle;
            end
            frame_stamp <= cam_count;
            frame_seen <= 1'b1;
        end
    end
end

(* ASYNC_REG = 1 *) reg [31:0] gray_s0;
(* ASYNC_REG = 1 *) reg [31:0] gray_s1;
(* ASYNC_REG = 1 *) reg line_toggle_s0;
(* ASYNC_REG = 1 *) reg line_toggle_s1;
reg line_toggle_s2;
(* ASYNC_REG = 1 *) reg frame_toggle_s0;
(* ASYNC_REG = 1 *) reg frame_toggle_s1;
reg frame_toggle_s2;
reg [15:0] line_data_s0;
reg [15:0] line_data_s1;
reg [31:0] frame_data_s0;
reg [31:0] frame_data_s1;

function [31:0] gray_to_bin;
    input [31:0] gray;
    integer i;
    begin
        gray_to_bin[31] = gray[31];
        for (i = 30; i >= 0; i = i - 1)
            gray_to_bin[i] = gray_to_bin[i + 1] ^ gray[i];
    end
endfunction

wire [31:0] cam_count_sys = gray_to_bin(gray_s1);
reg [31:0] previous_cam_count;
reg [24:0] second_count;

always @(posedge sys_clk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        gray_s0 <= 32'd0;
        gray_s1 <= 32'd0;
        line_toggle_s0 <= 1'b0;
        line_toggle_s1 <= 1'b0;
        line_toggle_s2 <= 1'b0;
        frame_toggle_s0 <= 1'b0;
        frame_toggle_s1 <= 1'b0;
        frame_toggle_s2 <= 1'b0;
        line_data_s0 <= 16'd0;
        line_data_s1 <= 16'd0;
        frame_data_s0 <= 32'd0;
        frame_data_s1 <= 32'd0;
        previous_cam_count <= 32'd0;
        second_count <= 25'd0;
        cam_pclk_hz <= 32'd0;
        line_period_pclk <= 16'd0;
        frame_period_pclk <= 32'd0;
    end else begin
        gray_s0 <= cam_gray;
        gray_s1 <= gray_s0;
        line_toggle_s0 <= line_toggle;
        line_toggle_s1 <= line_toggle_s0;
        line_toggle_s2 <= line_toggle_s1;
        line_data_s0 <= line_period_cam;
        line_data_s1 <= line_data_s0;
        frame_toggle_s0 <= frame_toggle;
        frame_toggle_s1 <= frame_toggle_s0;
        frame_toggle_s2 <= frame_toggle_s1;
        frame_data_s0 <= frame_period_cam;
        frame_data_s1 <= frame_data_s0;

        if (line_toggle_s1 != line_toggle_s2)
            line_period_pclk <= line_data_s1;
        if (frame_toggle_s1 != frame_toggle_s2)
            frame_period_pclk <= frame_data_s1;

        if (second_count == SYS_CLK_HZ - 1) begin
            second_count <= 25'd0;
            cam_pclk_hz <= cam_count_sys - previous_cam_count;
            previous_cam_count <= cam_count_sys;
        end else begin
            second_count <= second_count + 25'd1;
        end
    end
end

endmodule
