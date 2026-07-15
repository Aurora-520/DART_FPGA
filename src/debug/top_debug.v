module top (
    input sys_clk,
    input sys_rst_n,
    input button,
    output [5:0] led,
    output uart_tx,

    output cam_xclk,
    output cam_pwdn,
    output cam_rst_n,
    output cam_scl,
    inout cam_sda,

    input cam_pclk,
    input cam_vsync,
    input cam_href,
    input [7:0] cam_data,

    output tmds_clk_n,
    output tmds_clk_p,
    output [2:0] tmds_d_n,
    output [2:0] tmds_d_p,

    output [0:0] O_psram_ck,
    output [0:0] O_psram_ck_n,
    inout [7:0] IO_psram_dq,
    inout [0:0] IO_psram_rwds,
    output [0:0] O_psram_cs_n,
    output [0:0] O_psram_reset_n
);

wire vsync_r;
wire vsync_rose;
wire href_r;
wire href_prev;
wire [7:0] data_r;
wire [11:0] pixel_cnt;
wire [9:0] line_cnt;
wire synced;
wire [7:0] sample_p0;
wire [7:0] sample_p1;
wire [7:0] sample_p2;
wire [7:0] sample_p3;
wire [7:0] sample_p4;
wire [7:0] sample_p5;
wire [9:0] max_line_cnt_cam;
wire [11:0] max_pixel_cnt_cam;

ov9281_controller u_ov9281_controller (
    .sys_clk(sys_clk),
    .sys_rst_n(sys_rst_n),
    .cam_xclk(cam_xclk),
    .cam_pwdn(cam_pwdn),
    .cam_rst_n(cam_rst_n),
    .cam_scl(cam_scl),
    .cam_sda(cam_sda)
);

camera_capture u_camera_capture (
    .sys_rst_n(sys_rst_n),
    .cam_pclk(cam_pclk),
    .cam_vsync(cam_vsync),
    .cam_href(cam_href),
    .cam_data(cam_data),
    .vsync_r(vsync_r),
    .vsync_rose(vsync_rose),
    .href_r(href_r),
    .href_prev(href_prev),
    .data_r(data_r),
    .pixel_cnt(pixel_cnt),
    .line_cnt(line_cnt),
    .synced(synced),
    .sample_p0(sample_p0),
    .sample_p1(sample_p1),
    .sample_p2(sample_p2),
    .sample_p3(sample_p3),
    .sample_p4(sample_p4),
    .sample_p5(sample_p5),
    .max_line_cnt(max_line_cnt_cam),
    .max_pixel_cnt(max_pixel_cnt_cam)
);

wire [31:0] cam_pclk_hz_dbg;
wire [15:0] line_period_pclk_dbg;
wire [31:0] frame_period_pclk_dbg;

camera_timing_monitor u_camera_timing_monitor (
    .sys_clk(sys_clk),
    .sys_rst_n(sys_rst_n),
    .cam_pclk(cam_pclk),
    .vsync_rose(vsync_rose),
    .href_r(href_r),
    .href_prev(href_prev),
    .cam_pclk_hz(cam_pclk_hz_dbg),
    .line_period_pclk(line_period_pclk_dbg),
    .frame_period_pclk(frame_period_pclk_dbg)
);

wire clk_p5;
wire clk_pixel;
wire hdmi_pll_lock;
wire hdmi_resetn;

hdmi_clocking u_hdmi_clocking (
    .sys_clk(sys_clk),
    .sys_rst_n(sys_rst_n),
    .clk_p5(clk_p5),
    .clk_pixel(clk_pixel),
    .pll_lock(hdmi_pll_lock),
    .resetn(hdmi_resetn)
);

wire [7:0] rd_data;
wire [9:0] hcursor_out;
wire [9:0] vcursor_out;

psram_framebuffer u_psram_framebuffer (
    .sys_clk(sys_clk),
    .sys_rst_n(sys_rst_n),
    .cam_pclk(cam_pclk),
    .vsync_rose(vsync_rose),
    .href_r(href_r),
    .href_prev(href_prev),
    .data_r(data_r),
    .pixel_cnt(pixel_cnt),
    .line_cnt(line_cnt),
    .synced(synced),
    .clk_pixel(clk_pixel),
    .hdmi_resetn(hdmi_resetn),
    .hcursor_out(hcursor_out),
    .vcursor_out(vcursor_out),
    .rd_data(rd_data),
    .O_psram_ck(O_psram_ck),
    .O_psram_ck_n(O_psram_ck_n),
    .IO_psram_dq(IO_psram_dq),
    .IO_psram_rwds(IO_psram_rwds),
    .O_psram_cs_n(O_psram_cs_n),
    .O_psram_reset_n(O_psram_reset_n)
);

// Read-only hierarchical probes keep the original camera and frame-buffer
// modules behaviorally unchanged in this diagnostic build.
wire camera_config_done_dbg;
wire camera_config_error_dbg;
wire psram_pll_lock_dbg;
wire psram_calib_dbg;
wire line_wr_req_dbg;
wire line_rd_req_dbg;
wire psram_user_clk_dbg;
wire psram_user_resetn_dbg;
wire [2:0] psram_state_dbg;
wire [7:0] psram_read_word_count_dbg;
wire psram_read_data_valid_dbg;

assign camera_config_done_dbg = u_ov9281_controller.stream_enabled;
assign camera_config_error_dbg = (u_ov9281_controller.state == 4'd9);
assign psram_pll_lock_dbg = u_psram_framebuffer.pll_lock_psram;
assign psram_calib_dbg = u_psram_framebuffer.psram_init_calib;
assign line_wr_req_dbg = u_psram_framebuffer.line_wr_req;
assign line_rd_req_dbg = u_psram_framebuffer.line_rd_req;
assign psram_user_clk_dbg = u_psram_framebuffer.clk_out;
assign psram_user_resetn_dbg = u_psram_framebuffer.psram_user_resetn;
assign psram_state_dbg = u_psram_framebuffer.pstate;
assign psram_read_word_count_dbg = u_psram_framebuffer.wr_ptr;
assign psram_read_data_valid_dbg = u_psram_framebuffer.psram_rd_data_valid_pipe;

wire [9:0] last_write_lines_dbg;
wire [9:0] last_read_lines_dbg;
wire write_overrun_dbg;
wire read_overrun_dbg;
wire read_word_error_dbg;

pipeline_monitor u_pipeline_monitor (
    .sys_rst_n(sys_rst_n),
    .cam_pclk(cam_pclk),
    .vsync_rose(vsync_rose),
    .href_r(href_r),
    .href_prev(href_prev),
    .line_cnt(line_cnt),
    .line_wr_req(line_wr_req_dbg),
    .clk_pixel(clk_pixel),
    .hdmi_resetn(hdmi_resetn),
    .hcursor_out(hcursor_out),
    .vcursor_out(vcursor_out),
    .line_rd_req(line_rd_req_dbg),
    .psram_clk(psram_user_clk_dbg),
    .psram_resetn(psram_user_resetn_dbg),
    .psram_state(psram_state_dbg),
    .psram_read_word_count(psram_read_word_count_dbg),
    .psram_read_data_valid(psram_read_data_valid_dbg),
    .last_write_lines(last_write_lines_dbg),
    .last_read_lines(last_read_lines_dbg),
    .write_overrun(write_overrun_dbg),
    .read_overrun(read_overrun_dbg),
    .read_word_error(read_word_error_dbg)
);

wire test_mode_async;
system_diagnostics u_system_diagnostics (
    .sys_clk(sys_clk),
    .sys_rst_n(sys_rst_n),
    .button(button),
    .vsync_r(vsync_r),
    .max_pixel_count_async(max_pixel_cnt_cam),
    .max_line_count_async(max_line_cnt_cam),
    .cam_pclk_hz(cam_pclk_hz_dbg),
    .line_period_pclk(line_period_pclk_dbg),
    .frame_period_pclk(frame_period_pclk_dbg),
    .config_done_async(camera_config_done_dbg),
    .config_error_async(camera_config_error_dbg),
    .hdmi_pll_lock_async(hdmi_pll_lock),
    .psram_pll_lock_async(psram_pll_lock_dbg),
    .psram_calib_async(psram_calib_dbg),
    .write_lines_async(last_write_lines_dbg),
    .read_lines_async(last_read_lines_dbg),
    .write_overrun_async(write_overrun_dbg),
    .read_overrun_async(read_overrun_dbg),
    .read_word_error_async(read_word_error_dbg),
    .psram_state_async(psram_state_dbg),
    .led(led),
    .test_mode(test_mode_async),
    .uart_tx_out(uart_tx)
);

wire test_mode;
wire [9:0] max_line_cnt;
wire [11:0] max_pixel_cnt;

video_debug_cdc u_video_debug_cdc (
    .clk_pixel(clk_pixel),
    .resetn(hdmi_resetn),
    .test_mode_async(test_mode_async),
    .max_line_cnt_async(max_line_cnt_cam),
    .max_pixel_cnt_async(max_pixel_cnt_cam),
    .test_mode(test_mode),
    .max_line_cnt(max_line_cnt),
    .max_pixel_cnt(max_pixel_cnt)
);

wire [15:0] rd_addr;
svo_hdmi u_svo_hdmi (
    .clk(clk_pixel),
    .resetn(hdmi_resetn),
    .test_mode(test_mode),
    .max_line_cnt(max_line_cnt),
    .max_pixel_cnt(max_pixel_cnt),
    .clk_pixel(clk_pixel),
    .clk_5x_pixel(clk_p5),
    .locked(hdmi_pll_lock),
    .rd_addr(rd_addr),
    .rd_data(rd_data),
    .tmds_clk_n(tmds_clk_n),
    .tmds_clk_p(tmds_clk_p),
    .tmds_d_n(tmds_d_n),
    .tmds_d_p(tmds_d_p),
    .hcursor_out(hcursor_out),
    .vcursor_out(vcursor_out)
);

endmodule
