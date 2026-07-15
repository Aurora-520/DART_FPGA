module camera_capture (
    sys_rst_n,
    cam_pclk,
    cam_vsync,
    cam_href,
    cam_data,
    vsync_r,
    vsync_rose,
    href_r,
    href_prev,
    data_r,
    pixel_cnt,
    line_cnt,
    synced,
    sample_p0,
    sample_p1,
    sample_p2,
    sample_p3,
    sample_p4,
    sample_p5,
    max_line_cnt,
    max_pixel_cnt
);

input sys_rst_n;
input cam_pclk;
input cam_vsync;
input cam_href;
input [7:0] cam_data;
output vsync_r;
output vsync_rose;
output href_r;
output href_prev;
output [7:0] data_r;
output [11:0] pixel_cnt;
output [9:0] line_cnt;
output synced;
output [7:0] sample_p0;
output [7:0] sample_p1;
output [7:0] sample_p2;
output [7:0] sample_p3;
output [7:0] sample_p4;
output [7:0] sample_p5;
output [9:0] max_line_cnt;
output [11:0] max_pixel_cnt;
// 5. DVP Parallel Capture Logic (runs on cam_pclk clock domain)
// Direct single-register capture of raw DVP signals (no filtering).

reg vsync_r;
reg href_r;
reg [7:0] data_r;

always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        vsync_r <= 1'b0;
        href_r  <= 1'b0;
        data_r  <= 8'd0;
    end else begin
        vsync_r <= cam_vsync;
        href_r  <= cam_href;
        data_r  <= cam_data;
    end
end

reg [7:0] sample_p0;
reg [7:0] sample_p1;
reg [7:0] sample_p2;
reg [7:0] sample_p3;
reg [7:0] sample_p4;
reg [7:0] sample_p5;

reg [11:0] pixel_cnt;
reg [9:0] line_cnt;
reg synced;

reg vsync_prev;
reg href_prev;
always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        vsync_prev <= 1'b0;
        href_prev <= 1'b0;
    end else begin
        vsync_prev <= vsync_r;
        href_prev <= href_r;
    end
end

wire vsync_rose = vsync_r && !vsync_prev;
wire href_rose = href_r && !href_prev;


// Level-sensitive reset using vsync_r is extremely robust against clock glitches
// during vertical blanking. Holding counters at 0 during VSYNC high ensures alignment.
always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        pixel_cnt <= 12'd0;
        line_cnt <= 10'd0;
        synced <= 1'b0;
    end else if (vsync_r) begin
        pixel_cnt <= 12'd0;
        line_cnt <= 10'd0;
        synced <= 1'b0;
    end else begin
        if (!synced) begin
            // Sync to the very first HREF rising edge of the frame
            if (href_rose) begin
                synced <= 1'b1;
                pixel_cnt <= 12'd0;
                line_cnt <= 10'd0;
            end
        end else begin
            // Standard and raw DVP capture logic
            if (href_r) begin
                pixel_cnt <= pixel_cnt + 12'd1;
            end else begin
                pixel_cnt <= 12'd0;
                if (href_prev) begin // HREF falling edge (line end)
                    line_cnt <= line_cnt + 10'd1;
                end
            end
        end
    end
end

// Sample 6 pixels on row 400 (evenly spaced across 1280 pixels)
always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        sample_p0 <= 8'd0;
        sample_p1 <= 8'd0;
        sample_p2 <= 8'd0;
        sample_p3 <= 8'd0;
        sample_p4 <= 8'd0;
        sample_p5 <= 8'd0;
    end else if (line_cnt == 10'd400 && href_r) begin
        case (pixel_cnt)
            12'd200:  sample_p0 <= data_r;
            12'd400:  sample_p1 <= data_r;
            12'd600:  sample_p2 <= data_r;
            12'd800:  sample_p3 <= data_r;
            12'd1000: sample_p4 <= data_r;
            12'd1200: sample_p5 <= data_r;
        endcase
    end
end

// Diagnostic registers to measure camera output parameters in hardware
reg [9:0] max_line_cnt;
reg [11:0] max_pixel_cnt;

// Use temporary register to track maximum pixel_cnt during a frame
reg [11:0] pixel_cnt_max_temp;
always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        pixel_cnt_max_temp <= 12'd0;
    end else if (vsync_r) begin
        pixel_cnt_max_temp <= 12'd0;
    end else if (href_r && (pixel_cnt > pixel_cnt_max_temp)) begin
        pixel_cnt_max_temp <= pixel_cnt;
    end
end

// Keep VSYNC as data; using it as a clock consumes scarce clock-routing resources.
always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        max_line_cnt  <= 10'd0;
        max_pixel_cnt <= 12'd0;
    end else if (vsync_rose) begin
        max_line_cnt  <= line_cnt;
        max_pixel_cnt <= pixel_cnt_max_temp;
    end
end

endmodule
