module psram_framebuffer (
    sys_clk,
    sys_rst_n,
    cam_pclk,
    vsync_rose,
    href_r,
    href_prev,
    data_r,
    pixel_cnt,
    line_cnt,
    synced,
    clk_pixel,
    hdmi_resetn,
    hcursor_out,
    vcursor_out,
    rd_data,
    O_psram_ck,
    O_psram_ck_n,
    IO_psram_dq,
    IO_psram_rwds,
    O_psram_cs_n,
    O_psram_reset_n
);

input sys_clk;
input sys_rst_n;
input cam_pclk;
input vsync_rose;
input href_r;
input href_prev;
input [7:0] data_r;
input [11:0] pixel_cnt;
input [9:0] line_cnt;
input synced;
input clk_pixel;
input hdmi_resetn;
input [9:0] hcursor_out;
input [9:0] vcursor_out;
output [7:0] rd_data;
output [0:0] O_psram_ck;
output [0:0] O_psram_ck_n;
inout [7:0] IO_psram_dq;
inout [0:0] IO_psram_rwds;
output [0:0] O_psram_cs_n;
output [0:0] O_psram_reset_n;
// 1. PSRAM Clock Generation (108 MHz memory clock from 27 MHz sys_clk)
// The lower memory clock closes timing; the burst scheduler below preserves throughput.
wire clk_psram_108;
wire pll_lock_psram;

rPLL rpll_psram (
    .CLKOUT(clk_psram_108),
    .LOCK(pll_lock_psram),
    .CLKOUTP(),
    .CLKOUTD(),
    .CLKOUTD3(),
    .RESET(1'b0),
    .RESET_P(1'b0),
    .CLKIN(sys_clk),
    .CLKFB(1'b0),
    .FBDSEL(6'b0),
    .IDSEL(6'b0),
    .ODSEL(6'b0),
    .PSDA(4'b0),
    .DUTYDA(4'b0),
    .FDLY(4'b0)
);
defparam rpll_psram.FCLKIN = "27";
defparam rpll_psram.DYN_IDIV_SEL = "false";
defparam rpll_psram.IDIV_SEL = 0;
defparam rpll_psram.DYN_FBDIV_SEL = "false";
defparam rpll_psram.FBDIV_SEL = 3;
defparam rpll_psram.DYN_ODIV_SEL = "false";
defparam rpll_psram.ODIV_SEL = 4;
defparam rpll_psram.DEVICE = "GW1NR-9C";

// 2. PSRAM Memory Interface HS IP Instantiation
wire [31:0] psram_wr_data;
wire [31:0] psram_rd_data;
wire psram_rd_data_valid;
wire [20:0] psram_addr;
wire psram_cmd;
wire psram_cmd_en;
wire psram_init_calib;
wire clk_out; // 54 MHz user clock from IP

PSRAM_Memory_Interface_HS_Top psram_inst (
    .clk(sys_clk), // reference clock (27MHz)
    .memory_clk(clk_psram_108),
    .pll_lock(pll_lock_psram),
    .rst_n(sys_rst_n),
    
    // Physical PSRAM pins connected to top level ports
    .O_psram_ck(O_psram_ck),
    .O_psram_ck_n(O_psram_ck_n),
    .IO_psram_dq(IO_psram_dq),
    .IO_psram_rwds(IO_psram_rwds),
    .O_psram_cs_n(O_psram_cs_n),
    .O_psram_reset_n(O_psram_reset_n),
    
    // User Interface
    .wr_data(psram_wr_data),
    .rd_data(psram_rd_data),
    .rd_data_valid(psram_rd_data_valid),
    .addr(psram_addr),
    .cmd(psram_cmd),
    .cmd_en(psram_cmd_en),
    .init_calib(psram_init_calib),
    .clk_out(clk_out),
    .data_mask(4'b0000) // no byte masking (write all 4 bytes)
);

wire psram_user_resetn;
Reset_Sync u_psram_user_reset_sync (
    .resetn(psram_user_resetn),
    .ext_reset(sys_rst_n & pll_lock_psram & psram_init_calib),
    .clk(clk_out)
);

// 3. Triple-Buffering Frame Control Logic
reg [1:0] wr_frame = 2'd0;
reg [1:0] rd_frame = 2'd0;
reg [1:0] latest_wr_frame = 2'd0;
reg latest_wr_frame_valid = 1'b0;

// PSRAM -> pixel: completed-frame request/acknowledge handshake. The payload
// is written before the request toggle and held until the acknowledge returns.
reg [1:0] completed_frame_clkout = 2'd0;
reg completed_frame_toggle_clkout = 1'b0;
reg completed_frame_pending = 1'b0;
(* ASYNC_REG = 1 *) reg completed_frame_ack_clkout_s0;
(* ASYNC_REG = 1 *) reg completed_frame_ack_clkout_s1;

(* ASYNC_REG = 1 *) reg completed_frame_toggle_pixel_s0;
(* ASYNC_REG = 1 *) reg completed_frame_toggle_pixel_s1;
reg completed_frame_toggle_pixel_s2;
reg completed_frame_toggle_pixel_seen;
reg [1:0] completed_frame_data_pixel_s0;
reg [1:0] completed_frame_data_pixel_s1;
reg completed_frame_ack_pixel = 1'b0;

// Pixel -> camera: reader-frame ownership handshake. The camera writer does
// not reuse a newly displayed buffer until it has acknowledged this update.
reg rd_frame_toggle_pixel = 1'b0;
reg rd_frame_publish_pending = 1'b0;
(* ASYNC_REG = 1 *) reg rd_frame_ack_pixel_s0;
(* ASYNC_REG = 1 *) reg rd_frame_ack_pixel_s1;

(* ASYNC_REG = 1 *) reg rd_frame_toggle_cam_s0;
(* ASYNC_REG = 1 *) reg rd_frame_toggle_cam_s1;
reg rd_frame_toggle_cam_s2;
reg rd_frame_toggle_cam_seen;
reg [1:0] rd_frame_data_cam_s0;
reg [1:0] rd_frame_data_cam_s1;
reg [1:0] rd_frame_cam = 2'd0;
reg rd_frame_ack_cam = 1'b0;

always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        rd_frame_toggle_cam_s0 <= 1'b0;
        rd_frame_toggle_cam_s1 <= 1'b0;
        rd_frame_toggle_cam_s2 <= 1'b0;
        rd_frame_toggle_cam_seen <= 1'b0;
        rd_frame_data_cam_s0 <= 2'd0;
        rd_frame_data_cam_s1 <= 2'd0;
        rd_frame_cam <= 2'd0;
        rd_frame_ack_cam <= 1'b0;
    end else begin
        rd_frame_toggle_cam_s0 <= rd_frame_toggle_pixel;
        rd_frame_toggle_cam_s1 <= rd_frame_toggle_cam_s0;
        rd_frame_toggle_cam_s2 <= rd_frame_toggle_cam_s1;
        rd_frame_data_cam_s0 <= rd_frame;
        rd_frame_data_cam_s1 <= rd_frame_data_cam_s0;

        if (rd_frame_toggle_cam_s2 != rd_frame_toggle_cam_seen) begin
            rd_frame_cam <= rd_frame_data_cam_s1;
            rd_frame_toggle_cam_seen <= rd_frame_toggle_cam_s2;
            rd_frame_ack_cam <= rd_frame_toggle_cam_s2;
        end
    end
end

// Select the next writer buffer at camera-frame start, excluding both the
// buffer being displayed and the buffer just used by the writer.
always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        wr_frame <= 2'd0;
    end else if (vsync_rose) begin
        if (rd_frame_cam == 2'd0)
            wr_frame <= (wr_frame == 2'd1) ? 2'd2 : 2'd1;
        else if (rd_frame_cam == 2'd1)
            wr_frame <= (wr_frame == 2'd0) ? 2'd2 : 2'd0;
        else
            wr_frame <= (wr_frame == 2'd0) ? 2'd1 : 2'd0;
    end
end

always @(posedge clk_pixel or negedge hdmi_resetn) begin
    if (!hdmi_resetn) begin
        completed_frame_toggle_pixel_s0 <= 1'b0;
        completed_frame_toggle_pixel_s1 <= 1'b0;
        completed_frame_toggle_pixel_s2 <= 1'b0;
        completed_frame_toggle_pixel_seen <= 1'b0;
        completed_frame_data_pixel_s0 <= 2'd0;
        completed_frame_data_pixel_s1 <= 2'd0;
        completed_frame_ack_pixel <= 1'b0;
        latest_wr_frame <= 2'd0;
        latest_wr_frame_valid <= 1'b0;

        rd_frame <= 2'd0;
        rd_frame_toggle_pixel <= 1'b0;
        rd_frame_publish_pending <= 1'b0;
        rd_frame_ack_pixel_s0 <= 1'b0;
        rd_frame_ack_pixel_s1 <= 1'b0;
    end else begin
        completed_frame_toggle_pixel_s0 <= completed_frame_toggle_clkout;
        completed_frame_toggle_pixel_s1 <= completed_frame_toggle_pixel_s0;
        completed_frame_toggle_pixel_s2 <= completed_frame_toggle_pixel_s1;
        completed_frame_data_pixel_s0 <= completed_frame_clkout;
        completed_frame_data_pixel_s1 <= completed_frame_data_pixel_s0;

        rd_frame_ack_pixel_s0 <= rd_frame_ack_cam;
        rd_frame_ack_pixel_s1 <= rd_frame_ack_pixel_s0;

        if (completed_frame_toggle_pixel_s2 != completed_frame_toggle_pixel_seen) begin
            latest_wr_frame <= completed_frame_data_pixel_s1;
            latest_wr_frame_valid <= 1'b1;
            completed_frame_toggle_pixel_seen <= completed_frame_toggle_pixel_s2;
            completed_frame_ack_pixel <= completed_frame_toggle_pixel_s2;
        end

        // Change the bundled payload one cycle before toggling its request.
        if (rd_frame_publish_pending) begin
            rd_frame_toggle_pixel <= ~rd_frame_toggle_pixel;
            rd_frame_publish_pending <= 1'b0;
        end else if ((vcursor_out == 10'd0) && (hcursor_out == 10'd0) &&
                     latest_wr_frame_valid && (latest_wr_frame != rd_frame) &&
                     (rd_frame_ack_pixel_s1 == rd_frame_toggle_pixel)) begin
            rd_frame <= latest_wr_frame;
            rd_frame_publish_pending <= 1'b1;
        end
    end
end

localparam FRAME_OFFSET = 21'd256000; // 640x400 bytes per frame

function [20:0] frame_base_addr;
    input [1:0] frame_num;
    begin
        case (frame_num)
            2'd0: frame_base_addr = 21'd0;
            2'd1: frame_base_addr = FRAME_OFFSET;
            default: frame_base_addr = (FRAME_OFFSET << 1);
        endcase
    end
endfunction

// 4. Mixed-width Line Buffers (using 4 parallel banks to map cleanly to Block RAM)
// 640 bytes per line / 4 banks = 160 entries per bank.
// Write buffers are ping-pong (A/B) so consecutive camera lines don't race the PSRAM flush.
reg [7:0] bank_wr0_a [0:159];
reg [7:0] bank_wr1_a [0:159];
reg [7:0] bank_wr2_a [0:159];
reg [7:0] bank_wr3_a [0:159];

reg [7:0] bank_wr0_b [0:159];
reg [7:0] bank_wr1_b [0:159];
reg [7:0] bank_wr2_b [0:159];
reg [7:0] bank_wr3_b [0:159];

reg [7:0] bank_rd0_a [0:159];
reg [7:0] bank_rd1_a [0:159];
reg [7:0] bank_rd2_a [0:159];
reg [7:0] bank_rd3_a [0:159];

reg [7:0] bank_rd0_b [0:159];
reg [7:0] bank_rd1_b [0:159];
reg [7:0] bank_rd2_b [0:159];
reg [7:0] bank_rd3_b [0:159];

// Write Line Logic (camera clock domain: cam_pclk)
// Capture full 640x400 (no decimation). OV9281 is monochrome RAW8: 1 byte per pixel.
wire wr_en = synced && href_r && (line_cnt < 400) && (pixel_cnt < 640);

wire [9:0] cam_pixel_idx = pixel_cnt[9:0];    // 0..639 pixel index
wire [7:0] cam_bank_addr = cam_pixel_idx[9:2];
wire [1:0] cam_bank_sel  = cam_pixel_idx[1:0];

// Ping-pong select: even camera lines -> A, odd -> B
wire cam_wr_sel = line_cnt[0];

reg [7:0] cam_wr_data_pipe;
reg [7:0] cam_wr_addr_pipe;
reg [7:0] cam_wr_we_pipe;

// Pre-decode the destination bank one camera cycle before the RAM write. This
// keeps line/bank selection out of the inferred-RAM write-enable path.
always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        cam_wr_data_pipe <= 8'd0;
        cam_wr_addr_pipe <= 8'd0;
        cam_wr_we_pipe <= 8'd0;
    end else begin
        cam_wr_data_pipe <= data_r;
        cam_wr_addr_pipe <= cam_bank_addr;

        if (wr_en) begin
            case ({cam_wr_sel, cam_bank_sel})
                3'd0: cam_wr_we_pipe <= 8'b00000001;
                3'd1: cam_wr_we_pipe <= 8'b00000010;
                3'd2: cam_wr_we_pipe <= 8'b00000100;
                3'd3: cam_wr_we_pipe <= 8'b00001000;
                3'd4: cam_wr_we_pipe <= 8'b00010000;
                3'd5: cam_wr_we_pipe <= 8'b00100000;
                3'd6: cam_wr_we_pipe <= 8'b01000000;
                3'd7: cam_wr_we_pipe <= 8'b10000000;
            endcase
        end else begin
            cam_wr_we_pipe <= 8'd0;
        end
    end
end

always @(negedge cam_pclk) begin
    if (cam_wr_we_pipe[0]) bank_wr0_a[cam_wr_addr_pipe] <= cam_wr_data_pipe;
    if (cam_wr_we_pipe[1]) bank_wr1_a[cam_wr_addr_pipe] <= cam_wr_data_pipe;
    if (cam_wr_we_pipe[2]) bank_wr2_a[cam_wr_addr_pipe] <= cam_wr_data_pipe;
    if (cam_wr_we_pipe[3]) bank_wr3_a[cam_wr_addr_pipe] <= cam_wr_data_pipe;
    if (cam_wr_we_pipe[4]) bank_wr0_b[cam_wr_addr_pipe] <= cam_wr_data_pipe;
    if (cam_wr_we_pipe[5]) bank_wr1_b[cam_wr_addr_pipe] <= cam_wr_data_pipe;
    if (cam_wr_we_pipe[6]) bank_wr2_b[cam_wr_addr_pipe] <= cam_wr_data_pipe;
    if (cam_wr_we_pipe[7]) bank_wr3_b[cam_wr_addr_pipe] <= cam_wr_data_pipe;
end

// Write CDC Handshake
reg line_wr_req = 1'b0;
reg [8:0] wr_line_num = 9'd0;
reg wr_buf_sel = 1'b0;
reg [1:0] wr_frame_num = 2'd0;
reg line_wr_ack_sync_0, line_wr_ack_sync_1;

always @(negedge cam_pclk or negedge sys_rst_n) begin
    if (!sys_rst_n) begin
        line_wr_req <= 1'b0;
        wr_line_num <= 9'd0;
        wr_buf_sel <= 1'b0;
        wr_frame_num <= 2'd0;
        line_wr_ack_sync_0 <= 1'b0;
        line_wr_ack_sync_1 <= 1'b0;
    end else begin
        line_wr_ack_sync_0 <= line_wr_ack;
        line_wr_ack_sync_1 <= line_wr_ack_sync_0;

        if (!line_wr_req) begin
            // Trigger write at the end of every active camera row
            if (href_prev && !href_r && (line_cnt < 400)) begin
                line_wr_req <= 1'b1;
                wr_line_num <= line_cnt[8:0];
                wr_buf_sel  <= line_cnt[0]; // which ping-pong buffer holds this line
                wr_frame_num <= wr_frame;
            end
        end else begin
            if (line_wr_ack_sync_1) begin
                line_wr_req <= 1'b0;
            end
        end
    end
end

// 5. HDMI Display Timing and CDC Read Handshake (clk_pixel domain)
wire [9:0] hcursor_out;
wire [9:0] vcursor_out;

reg [9:0] hcursor_r;
always @(posedge clk_pixel or negedge hdmi_resetn) begin
    if (!hdmi_resetn)
        hcursor_r <= 10'd0;
    else
        hcursor_r <= hcursor_out;
end

wire line_done = (hcursor_r == 10'd639 && hcursor_out == 10'd0);

reg line_rd_req = 1'b0;
reg [8:0] rd_line_num = 9'd0;
reg [1:0] rd_frame_num = 2'd0;
reg line_rd_ack_sync_0, line_rd_ack_sync_1;

always @(posedge clk_pixel or negedge hdmi_resetn) begin
    if (!hdmi_resetn) begin
        line_rd_req <= 1'b0;
        rd_line_num <= 9'd0;
        rd_frame_num <= 2'd0;
        line_rd_ack_sync_0 <= 1'b0;
        line_rd_ack_sync_1 <= 1'b0;
    end else begin
        line_rd_ack_sync_0 <= line_rd_ack;
        line_rd_ack_sync_1 <= line_rd_ack_sync_0;

        if (!line_rd_req) begin
            // Prefetch each camera line one HDMI line ahead (1:1 mapping).
            // While scanning line at vcursor, fetch camera line (vcursor+1-40)
            // displayed next. Active camera lines 0..399 map to HDMI lines 40..439.
            if (line_done && (vcursor_out >= 10'd39) && (vcursor_out <= 10'd438)) begin
                line_rd_req <= 1'b1;
                rd_line_num <= vcursor_out[8:0] + 9'd1 - 9'd40;
                rd_frame_num <= rd_frame;
            end
        end else begin
            if (line_rd_ack_sync_1) begin
                line_rd_req <= 1'b0;
            end
        end
    end
end

// Line buffer read index calculation for HDMI display (1:1, no upscale)
wire [9:0] next_hcursor = (hcursor_out == 10'd639) ? 10'd0 : (hcursor_out + 10'd1);
wire [9:0] next_vcursor_for_rd = (hcursor_out == 10'd639) ? ((vcursor_out == 10'd479) ? 10'd0 : (vcursor_out + 10'd1)) : vcursor_out;
wire [9:0] rd_buf_addr = next_hcursor;                       // full 640-pixel byte index
wire [9:0] rd_line_idx_for_buf = next_vcursor_for_rd - 10'd40; // camera line currently displayed
wire rd_buf_sel = rd_line_idx_for_buf[0];
reg [7:0] rd_data; // 8-bit read data fed to svo_hdmi_inst

always @(posedge clk_pixel) begin
    if (rd_buf_sel) begin
        case (rd_buf_addr[1:0])
            2'd0: rd_data <= bank_rd0_b[rd_buf_addr[9:2]];
            2'd1: rd_data <= bank_rd1_b[rd_buf_addr[9:2]];
            2'd2: rd_data <= bank_rd2_b[rd_buf_addr[9:2]];
            2'd3: rd_data <= bank_rd3_b[rd_buf_addr[9:2]];
        endcase
    end else begin
        case (rd_buf_addr[1:0])
            2'd0: rd_data <= bank_rd0_a[rd_buf_addr[9:2]];
            2'd1: rd_data <= bank_rd1_a[rd_buf_addr[9:2]];
            2'd2: rd_data <= bank_rd2_a[rd_buf_addr[9:2]];
            2'd3: rd_data <= bank_rd3_a[rd_buf_addr[9:2]];
        endcase
    end
end

// 6. PSRAM Arbiter State Machine (clk_out domain: 54 MHz)
(* ASYNC_REG = 1 *) reg line_wr_req_sync_0, line_wr_req_sync_1;
(* ASYNC_REG = 1 *) reg line_rd_req_sync_0, line_rd_req_sync_1;
reg [8:0] wr_line_num_clkout_0, wr_line_num_clkout_1;
reg wr_buf_sel_clkout_0, wr_buf_sel_clkout_1;
reg [1:0] wr_frame_num_clkout_0, wr_frame_num_clkout_1;
reg [8:0] rd_line_num_clkout_0, rd_line_num_clkout_1;
reg [1:0] rd_frame_num_clkout_0, rd_frame_num_clkout_1;

reg [8:0] wr_line_num_latch;
reg wr_buf_sel_latch;
reg [1:0] wr_frame_num_latch;
reg [8:0] rd_line_num_latch;
reg [1:0] rd_frame_num_latch;

always @(posedge clk_out or negedge psram_user_resetn) begin
    if (!psram_user_resetn) begin
        line_wr_req_sync_0 <= 1'b0;
        line_wr_req_sync_1 <= 1'b0;
        line_rd_req_sync_0 <= 1'b0;
        line_rd_req_sync_1 <= 1'b0;
        wr_line_num_clkout_0 <= 9'd0;
        wr_line_num_clkout_1 <= 9'd0;
        wr_buf_sel_clkout_0 <= 1'b0;
        wr_buf_sel_clkout_1 <= 1'b0;
        wr_frame_num_clkout_0 <= 2'd0;
        wr_frame_num_clkout_1 <= 2'd0;
        rd_line_num_clkout_0 <= 9'd0;
        rd_line_num_clkout_1 <= 9'd0;
        rd_frame_num_clkout_0 <= 2'd0;
        rd_frame_num_clkout_1 <= 2'd0;
        completed_frame_ack_clkout_s0 <= 1'b0;
        completed_frame_ack_clkout_s1 <= 1'b0;
    end else begin
        line_wr_req_sync_0 <= line_wr_req;
        line_wr_req_sync_1 <= line_wr_req_sync_0;
        line_rd_req_sync_0 <= line_rd_req;
        line_rd_req_sync_1 <= line_rd_req_sync_0;
        wr_line_num_clkout_0 <= wr_line_num;
        wr_line_num_clkout_1 <= wr_line_num_clkout_0;
        wr_buf_sel_clkout_0 <= wr_buf_sel;
        wr_buf_sel_clkout_1 <= wr_buf_sel_clkout_0;
        wr_frame_num_clkout_0 <= wr_frame_num;
        wr_frame_num_clkout_1 <= wr_frame_num_clkout_0;
        rd_line_num_clkout_0 <= rd_line_num;
        rd_line_num_clkout_1 <= rd_line_num_clkout_0;
        rd_frame_num_clkout_0 <= rd_frame_num;
        rd_frame_num_clkout_1 <= rd_frame_num_clkout_0;
        completed_frame_ack_clkout_s0 <= completed_frame_ack_pixel;
        completed_frame_ack_clkout_s1 <= completed_frame_ack_clkout_s0;
    end
end

localparam S_IDLE       = 3'd0;
localparam S_READ_CMD   = 3'd1;
localparam S_READ_WAIT  = 3'd2;
localparam S_READ_DONE  = 3'd3;
localparam S_WRITE_CMD  = 3'd4;
localparam S_WRITE_DATA = 3'd5;
localparam S_WRITE_WAIT = 3'd6;
localparam S_WRITE_DONE = 3'd7;

reg [2:0] pstate = S_IDLE;
reg [4:0] burst_num = 5'd0;     // 0..19 (20 bursts of 8 words = 160 words = 640 bytes)
reg [4:0] cmd_timer = 5'd0;
reg [2:0] write_beat_cnt = 3'd0;
reg [7:0] wr_ptr = 8'd0;        // 0..159 read-data word pointer

// Keep adjacent 32-byte commands about 389 ns apart: 21 cycles at 54 MHz.
// The original 83.25 MHz design used 33 cycles, or about 396 ns.
localparam [4:0] BURST_TIMER_MAX = 5'd19;

reg line_wr_ack = 1'b0;
reg line_rd_ack = 1'b0;

reg psram_cmd_en_r = 1'b0;
reg psram_cmd_r = 1'b0;
reg [20:0] psram_addr_r = 21'd0;

assign psram_cmd_en = psram_cmd_en_r;
assign psram_cmd    = psram_cmd_r;
assign psram_addr   = psram_addr_r;

// Combinational pipeline address for reading from bank_wr (word index 0..159)
reg [7:0] wr_bank_rd_addr;
always @(*) begin
    if (pstate == S_IDLE) begin
        wr_bank_rd_addr = 8'd0; // pre-fetch first word of burst 0
    end else if (pstate == S_WRITE_CMD) begin
        wr_bank_rd_addr = {burst_num, 3'd0}; // first captured beat must be word0 (addr leads data by 1 clk_out)
    end else if (pstate == S_WRITE_DATA) begin
        if (write_beat_cnt < 3'd7)
            wr_bank_rd_addr = {burst_num, 3'd0} + {5'd0, write_beat_cnt} + 8'd1;
        else // write_beat_cnt == 7
            wr_bank_rd_addr = {(burst_num + 5'd1), 3'd0}; // pre-fetch first word of next burst
    end else begin
        wr_bank_rd_addr = 8'd0;
    end
end

// Register the bank_wr read data in clk_out domain. The buffer select is part
// of the bundled line-request payload latched by the arbiter.
reg [31:0] psram_wr_data_r = 32'd0;
assign psram_wr_data = psram_wr_data_r;

always @(posedge clk_out) begin
    if (wr_buf_sel_latch) begin
        psram_wr_data_r <= {
            bank_wr3_b[wr_bank_rd_addr],
            bank_wr2_b[wr_bank_rd_addr],
            bank_wr1_b[wr_bank_rd_addr],
            bank_wr0_b[wr_bank_rd_addr]
        };
    end else begin
        psram_wr_data_r <= {
            bank_wr3_a[wr_bank_rd_addr],
            bank_wr2_a[wr_bank_rd_addr],
            bank_wr1_a[wr_bank_rd_addr],
            bank_wr0_a[wr_bank_rd_addr]
        };
    end
end

always @(posedge clk_out or negedge psram_user_resetn) begin
    if (!psram_user_resetn) begin
        pstate <= S_IDLE;
        burst_num <= 5'd0;
        cmd_timer <= 5'd0;
        write_beat_cnt <= 3'd0;
        wr_line_num_latch <= 9'd0;
        wr_buf_sel_latch <= 1'b0;
        wr_frame_num_latch <= 2'd0;
        rd_line_num_latch <= 9'd0;
        rd_frame_num_latch <= 2'd0;
        line_wr_ack <= 1'b0;
        line_rd_ack <= 1'b0;
        psram_cmd_en_r <= 1'b0;
        psram_cmd_r <= 1'b0;
        psram_addr_r <= 21'd0;
        completed_frame_clkout <= 2'd0;
        completed_frame_toggle_clkout <= 1'b0;
        completed_frame_pending <= 1'b0;
    end else begin
        if (completed_frame_pending &&
            (completed_frame_ack_clkout_s1 == completed_frame_toggle_clkout)) begin
            completed_frame_toggle_clkout <= ~completed_frame_toggle_clkout;
            completed_frame_pending <= 1'b0;
        end

        case (pstate)
            S_IDLE: begin
                burst_num <= 5'd0;
                cmd_timer <= 5'd0;
                write_beat_cnt <= 3'd0;
                psram_cmd_en_r <= 1'b0;
                
                if (psram_init_calib) begin
                    // Prioritize read requests to avoid screen flickering
                    if (line_rd_req_sync_1 && !line_rd_ack) begin
                        rd_line_num_latch <= rd_line_num_clkout_1;
                        rd_frame_num_latch <= rd_frame_num_clkout_1;
                        pstate <= S_READ_CMD;
                    end else if (line_wr_req_sync_1 && !line_wr_ack) begin
                        wr_line_num_latch <= wr_line_num_clkout_1;
                        wr_buf_sel_latch <= wr_buf_sel_clkout_1;
                        wr_frame_num_latch <= wr_frame_num_clkout_1;
                        pstate <= S_WRITE_CMD;
                    end
                end
                
                if (!line_wr_req_sync_1) begin
                    line_wr_ack <= 1'b0;
                end
                if (!line_rd_req_sync_1) begin
                    line_rd_ack <= 1'b0;
                end
            end
            
            S_READ_CMD: begin
                psram_cmd_en_r <= 1'b1;
                psram_cmd_r <= 1'b0; // Read command
                psram_addr_r <= frame_base_addr(rd_frame_num_latch) +
                                {rd_line_num_latch, 9'b0} +
                                {rd_line_num_latch, 7'b0} +
                                {burst_num, 5'b0};
                cmd_timer <= 5'd0;
                pstate <= S_READ_WAIT;
            end

            S_READ_WAIT: begin
                psram_cmd_en_r <= 1'b0;
                cmd_timer <= cmd_timer + 5'd1;

                if (cmd_timer >= BURST_TIMER_MAX) begin
                    if (burst_num < 5'd19) begin
                        burst_num <= burst_num + 5'd1;
                        pstate <= S_READ_CMD;
                    end else begin
                        pstate <= S_READ_DONE;
                    end
                end
            end

            S_READ_DONE: begin
                if (wr_ptr == 8'd160) begin
                    line_rd_ack <= 1'b1;
                    if (!line_rd_req_sync_1) begin
                        line_rd_ack <= 1'b0;
                        pstate <= S_IDLE;
                    end
                end
            end
            
            S_WRITE_CMD: begin
                psram_cmd_en_r <= 1'b1;
                psram_cmd_r <= 1'b1; // Write command
                psram_addr_r <= frame_base_addr(wr_frame_num_latch) +
                                {wr_line_num_latch, 9'b0} +
                                {wr_line_num_latch, 7'b0} +
                                {burst_num, 5'b0};
                cmd_timer <= 5'd0;
                write_beat_cnt <= 3'd0;
                pstate <= S_WRITE_DATA;
            end
            
            S_WRITE_DATA: begin
                psram_cmd_en_r <= 1'b0;
                cmd_timer <= cmd_timer + 5'd1;
                write_beat_cnt <= write_beat_cnt + 3'd1;
                
                if (write_beat_cnt == 3'd7) begin
                    pstate <= S_WRITE_WAIT;
                end
            end
            
            S_WRITE_WAIT: begin
                cmd_timer <= cmd_timer + 5'd1;

                if (cmd_timer >= BURST_TIMER_MAX) begin
                    if (burst_num < 5'd19) begin
                        burst_num <= burst_num + 5'd1;
                        pstate <= S_WRITE_CMD;
                    end else begin
                        pstate <= S_WRITE_DONE;
                    end
                end
            end
            
            S_WRITE_DONE: begin
                line_wr_ack <= 1'b1;

                // A frame becomes visible to HDMI only after the final line's
                // complete PSRAM write has reached the acknowledge state.
                if (!line_wr_ack && (wr_line_num_latch == 9'd399) &&
                    !completed_frame_pending &&
                    (completed_frame_ack_clkout_s1 == completed_frame_toggle_clkout)) begin
                    completed_frame_clkout <= wr_frame_num_latch;
                    completed_frame_pending <= 1'b1;
                end

                if (!line_wr_req_sync_1) begin
                    line_wr_ack <= 1'b0;
                    pstate <= S_IDLE;
                end
            end
            
            default: pstate <= S_IDLE;
        endcase
    end
end

// Pipeline PSRAM read data before the line-buffer write to keep this path local.
reg [31:0] psram_rd_data_pipe;
reg psram_rd_data_valid_pipe;
always @(posedge clk_out or negedge psram_user_resetn) begin
    if (!psram_user_resetn) begin
        psram_rd_data_pipe <= 32'd0;
        psram_rd_data_valid_pipe <= 1'b0;
    end else begin
        psram_rd_data_valid_pipe <= psram_rd_data_valid;
        if (psram_rd_data_valid)
            psram_rd_data_pipe <= psram_rd_data;
    end
end

// Write to bank_rd in clk_out domain when read data is valid
always @(posedge clk_out) begin
    if (psram_rd_data_valid_pipe) begin
        if (rd_line_num_latch[0]) begin
            bank_rd0_b[wr_ptr] <= psram_rd_data_pipe[7:0];
            bank_rd1_b[wr_ptr] <= psram_rd_data_pipe[15:8];
            bank_rd2_b[wr_ptr] <= psram_rd_data_pipe[23:16];
            bank_rd3_b[wr_ptr] <= psram_rd_data_pipe[31:24];
        end else begin
            bank_rd0_a[wr_ptr] <= psram_rd_data_pipe[7:0];
            bank_rd1_a[wr_ptr] <= psram_rd_data_pipe[15:8];
            bank_rd2_a[wr_ptr] <= psram_rd_data_pipe[23:16];
            bank_rd3_a[wr_ptr] <= psram_rd_data_pipe[31:24];
        end
    end
end

always @(posedge clk_out or negedge psram_user_resetn) begin
    if (!psram_user_resetn) begin
        wr_ptr <= 8'd0;
    end else begin
        if (psram_rd_data_valid_pipe) begin
            wr_ptr <= wr_ptr + 8'd1;
        end
        if (pstate == S_IDLE) begin
            wr_ptr <= 8'd0;
        end
    end
end

endmodule
