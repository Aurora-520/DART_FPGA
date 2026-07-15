module pipeline_monitor (
    input wire sys_rst_n,

    input wire cam_pclk,
    input wire vsync_rose,
    input wire href_r,
    input wire href_prev,
    input wire [9:0] line_cnt,
    input wire line_wr_req,

    input wire clk_pixel,
    input wire hdmi_resetn,
    input wire [9:0] hcursor_out,
    input wire [9:0] vcursor_out,
    input wire line_rd_req,

    input wire psram_clk,
    input wire psram_resetn,
    input wire [2:0] psram_state,
    input wire [7:0] psram_read_word_count,
    input wire psram_read_data_valid,

    output reg [9:0] last_write_lines,
    output reg [9:0] last_read_lines,
    output reg write_overrun,
    output reg read_overrun,
    output reg read_word_error
);

wire camera_write_slot = href_prev && !href_r && (line_cnt < 10'd400);
reg [9:0] write_line_count;
reg psram_ready_cam_0;
reg psram_ready_cam_1;
reg write_monitor_armed;

always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        psram_ready_cam_0 <= 1'b0;
        psram_ready_cam_1 <= 1'b0;
        write_monitor_armed <= 1'b0;
        write_line_count <= 10'd0;
        last_write_lines <= 10'd0;
        write_overrun <= 1'b0;
    end else begin
        psram_ready_cam_0 <= psram_resetn;
        psram_ready_cam_1 <= psram_ready_cam_0;

        if (!psram_ready_cam_1) begin
            write_monitor_armed <= 1'b0;
            write_line_count <= 10'd0;
            last_write_lines <= 10'd0;
            write_overrun <= 1'b0;
        end else if (vsync_rose) begin
            if (write_monitor_armed)
                last_write_lines <= write_line_count;
            write_line_count <= 10'd0;
            write_monitor_armed <= 1'b1;
        end else if (write_monitor_armed && camera_write_slot) begin
            if (!line_wr_req)
                write_line_count <= write_line_count + 10'd1;
            else
                write_overrun <= 1'b1;
        end
    end
end

wire display_read_slot = (hcursor_out == 10'd0) &&
                         (vcursor_out >= 10'd39) &&
                         (vcursor_out <= 10'd438);
wire display_frame_start = (hcursor_out == 10'd0) && (vcursor_out == 10'd0);
reg [9:0] read_line_count;
reg psram_ready_pixel_0;
reg psram_ready_pixel_1;
reg read_monitor_armed;

always @(posedge clk_pixel or negedge hdmi_resetn) begin
    if (!hdmi_resetn) begin
        psram_ready_pixel_0 <= 1'b0;
        psram_ready_pixel_1 <= 1'b0;
        read_monitor_armed <= 1'b0;
        read_line_count <= 10'd0;
        last_read_lines <= 10'd0;
        read_overrun <= 1'b0;
    end else begin
        psram_ready_pixel_0 <= psram_resetn;
        psram_ready_pixel_1 <= psram_ready_pixel_0;

        if (!psram_ready_pixel_1) begin
            read_monitor_armed <= 1'b0;
            read_line_count <= 10'd0;
            last_read_lines <= 10'd0;
            read_overrun <= 1'b0;
        end else if (display_frame_start) begin
            if (read_monitor_armed)
                last_read_lines <= read_line_count;
            read_line_count <= 10'd0;
            read_monitor_armed <= 1'b1;
        end else if (read_monitor_armed && display_read_slot) begin
            if (!line_rd_req)
                read_line_count <= read_line_count + 10'd1;
            else
                read_overrun <= 1'b1;
        end
    end
end

localparam [2:0] S_READ_DONE = 3'd3;
reg [11:0] read_done_wait;

always @(posedge psram_clk or negedge psram_resetn) begin
    if (!psram_resetn) begin
        read_done_wait <= 12'd0;
        read_word_error <= 1'b0;
    end else begin
        if (psram_state != S_READ_DONE) begin
            read_done_wait <= 12'd0;
        end else if (psram_read_word_count != 8'd160) begin
            if (read_done_wait != 12'hFFF)
                read_done_wait <= read_done_wait + 12'd1;
            if (read_done_wait == 12'hFFE)
                read_word_error <= 1'b1;
        end

        if (psram_read_data_valid && (psram_read_word_count >= 8'd160))
            read_word_error <= 1'b1;
    end
end

endmodule
