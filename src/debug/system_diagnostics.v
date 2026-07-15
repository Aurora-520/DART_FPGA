module system_diagnostics (
    input wire sys_clk,
    input wire sys_rst_n,
    input wire button,
    input wire vsync_r,
    input wire [11:0] max_pixel_count_async,
    input wire [9:0] max_line_count_async,
    input wire [31:0] cam_pclk_hz,
    input wire [15:0] line_period_pclk,
    input wire [31:0] frame_period_pclk,
    input wire config_done_async,
    input wire config_error_async,
    input wire hdmi_pll_lock_async,
    input wire psram_pll_lock_async,
    input wire psram_calib_async,
    input wire [9:0] write_lines_async,
    input wire [9:0] read_lines_async,
    input wire write_overrun_async,
    input wire read_overrun_async,
    input wire read_word_error_async,
    input wire [2:0] psram_state_async,
    output wire [5:0] led,
    output wire test_mode,
    output wire uart_tx_out
);

reg vsync_sys_0;
reg vsync_sys_1;
reg vsync_sys_2;

reg config_done_0;
reg config_done_1;
reg config_error_0;
reg config_error_1;
reg hdmi_pll_lock_0;
reg hdmi_pll_lock_1;
reg psram_pll_lock_0;
reg psram_pll_lock_1;
reg psram_calib_0;
reg psram_calib_1;
reg write_overrun_0;
reg write_overrun_1;
reg read_overrun_0;
reg read_overrun_1;
reg read_word_error_0;
reg read_word_error_1;

reg [11:0] max_pixel_count_0;
reg [11:0] max_pixel_count_1;
reg [9:0] max_line_count_0;
reg [9:0] max_line_count_1;
reg [9:0] write_lines_0;
reg [9:0] write_lines_1;
reg [9:0] read_lines_0;
reg [9:0] read_lines_1;
reg [2:0] psram_state_0;
reg [2:0] psram_state_1;

always @(posedge sys_clk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        vsync_sys_0 <= 1'b0;
        vsync_sys_1 <= 1'b0;
        vsync_sys_2 <= 1'b0;
        config_done_0 <= 1'b0;
        config_done_1 <= 1'b0;
        config_error_0 <= 1'b0;
        config_error_1 <= 1'b0;
        hdmi_pll_lock_0 <= 1'b0;
        hdmi_pll_lock_1 <= 1'b0;
        psram_pll_lock_0 <= 1'b0;
        psram_pll_lock_1 <= 1'b0;
        psram_calib_0 <= 1'b0;
        psram_calib_1 <= 1'b0;
        write_overrun_0 <= 1'b0;
        write_overrun_1 <= 1'b0;
        read_overrun_0 <= 1'b0;
        read_overrun_1 <= 1'b0;
        read_word_error_0 <= 1'b0;
        read_word_error_1 <= 1'b0;
        max_pixel_count_0 <= 12'd0;
        max_pixel_count_1 <= 12'd0;
        max_line_count_0 <= 10'd0;
        max_line_count_1 <= 10'd0;
        write_lines_0 <= 10'd0;
        write_lines_1 <= 10'd0;
        read_lines_0 <= 10'd0;
        read_lines_1 <= 10'd0;
        psram_state_0 <= 3'd0;
        psram_state_1 <= 3'd0;
    end else begin
        vsync_sys_0 <= vsync_r;
        vsync_sys_1 <= vsync_sys_0;
        vsync_sys_2 <= vsync_sys_1;
        config_done_0 <= config_done_async;
        config_done_1 <= config_done_0;
        config_error_0 <= config_error_async;
        config_error_1 <= config_error_0;
        hdmi_pll_lock_0 <= hdmi_pll_lock_async;
        hdmi_pll_lock_1 <= hdmi_pll_lock_0;
        psram_pll_lock_0 <= psram_pll_lock_async;
        psram_pll_lock_1 <= psram_pll_lock_0;
        psram_calib_0 <= psram_calib_async;
        psram_calib_1 <= psram_calib_0;
        write_overrun_0 <= write_overrun_async;
        write_overrun_1 <= write_overrun_0;
        read_overrun_0 <= read_overrun_async;
        read_overrun_1 <= read_overrun_0;
        read_word_error_0 <= read_word_error_async;
        read_word_error_1 <= read_word_error_0;
        max_pixel_count_0 <= max_pixel_count_async;
        max_pixel_count_1 <= max_pixel_count_0;
        max_line_count_0 <= max_line_count_async;
        max_line_count_1 <= max_line_count_0;
        write_lines_0 <= write_lines_async;
        write_lines_1 <= write_lines_0;
        read_lines_0 <= read_lines_async;
        read_lines_1 <= read_lines_0;
        psram_state_0 <= psram_state_async;
        psram_state_1 <= psram_state_0;
    end
end

wire vsync_sys_rose = vsync_sys_1 && !vsync_sys_2;

reg [24:0] second_count;
reg report_pulse;
reg [7:0] frame_count;
reg [7:0] frame_rate;
reg camera_alive;

always @(posedge sys_clk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        second_count <= 25'd0;
        report_pulse <= 1'b0;
        frame_count <= 8'd0;
        frame_rate <= 8'd0;
        camera_alive <= 1'b0;
    end else begin
        report_pulse <= 1'b0;

        if (second_count == 25'd26999999) begin
            second_count <= 25'd0;
            report_pulse <= 1'b1;
            if (vsync_sys_rose) begin
                frame_rate <= frame_count + 8'd1;
                camera_alive <= 1'b1;
            end else begin
                frame_rate <= frame_count;
                camera_alive <= (frame_count != 8'd0);
            end
            frame_count <= 8'd0;
        end else begin
            second_count <= second_count + 25'd1;
            if (vsync_sys_rose && (frame_count != 8'hFF))
                frame_count <= frame_count + 8'd1;
        end
    end
end

reg [19:0] button_sample_count;
reg button_state;
reg button_prev;
reg display_mode;

always @(posedge sys_clk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        button_sample_count <= 20'd0;
        button_state <= 1'b1;
        button_prev <= 1'b1;
        display_mode <= 1'b0;
    end else begin
        button_sample_count <= button_sample_count + 20'd1;
        if (button_sample_count == 20'd0)
            button_state <= button;

        button_prev <= button_state;
        if (button_prev && !button_state)
            display_mode <= ~display_mode;
    end
end

assign test_mode = display_mode;

reg [23:0] heartbeat_count;
always @(posedge sys_clk or negedge sys_rst_n) begin
    if (!sys_rst_n)
        heartbeat_count <= 24'd0;
    else
        heartbeat_count <= heartbeat_count + 24'd1;
end

wire any_error = config_error_1 || write_overrun_1 ||
                 read_overrun_1 || read_word_error_1;

// LEDs are active-low on Tang Nano 9K.
assign led[0] = heartbeat_count[23];
assign led[1] = ~config_done_1;
assign led[2] = ~camera_alive;
assign led[3] = ~hdmi_pll_lock_1;
assign led[4] = ~psram_calib_1;
assign led[5] = ~any_error;

uart_telemetry u_uart_telemetry (
    .clk(sys_clk),
    .resetn(sys_rst_n),
    .send_report(report_pulse),
    .config_done(config_done_1),
    .config_error(config_error_1),
    .camera_alive(camera_alive),
    .frame_rate(frame_rate),
    .max_pixel_count(max_pixel_count_1),
    .max_line_count(max_line_count_1),
    .cam_pclk_hz(cam_pclk_hz),
    .line_period_pclk(line_period_pclk),
    .frame_period_pclk(frame_period_pclk),
    .hdmi_pll_lock(hdmi_pll_lock_1),
    .psram_pll_lock(psram_pll_lock_1),
    .psram_calib(psram_calib_1),
    .write_lines(write_lines_1),
    .read_lines(read_lines_1),
    .write_overrun(write_overrun_1),
    .read_overrun(read_overrun_1),
    .read_word_error(read_word_error_1),
    .psram_state(psram_state_1),
    .uart_tx_out(uart_tx_out)
);

endmodule
