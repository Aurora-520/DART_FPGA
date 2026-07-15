module uart_telemetry (
    input wire clk,
    input wire resetn,
    input wire send_report,
    input wire config_done,
    input wire config_error,
    input wire camera_alive,
    input wire [7:0] frame_rate,
    input wire [11:0] max_pixel_count,
    input wire [9:0] max_line_count,
    input wire [31:0] cam_pclk_hz,
    input wire [15:0] line_period_pclk,
    input wire [31:0] frame_period_pclk,
    input wire hdmi_pll_lock,
    input wire psram_pll_lock,
    input wire psram_calib,
    input wire [9:0] write_lines,
    input wire [9:0] read_lines,
    input wire write_overrun,
    input wire read_overrun,
    input wire read_word_error,
    input wire [2:0] psram_state,
    output wire uart_tx_out
);

reg config_done_l;
reg config_error_l;
reg camera_alive_l;
reg [7:0] frame_rate_l;
reg [11:0] max_pixel_count_l;
reg [9:0] max_line_count_l;
reg [31:0] cam_pclk_hz_l;
reg [15:0] line_period_pclk_l;
reg [31:0] frame_period_pclk_l;
reg hdmi_pll_lock_l;
reg psram_pll_lock_l;
reg psram_calib_l;
reg [9:0] write_lines_l;
reg [9:0] read_lines_l;
reg write_overrun_l;
reg read_overrun_l;
reg read_word_error_l;
reg [2:0] psram_state_l;

reg sending;
reg [6:0] char_index;
reg [7:0] tx_data;
reg tx_send;
wire tx_busy;

uart_tx #(
    .CLK_HZ(27000000),
    .BAUD(115200)
) u_uart_tx (
    .clk(clk),
    .resetn(resetn),
    .data(tx_data),
    .send(tx_send),
    .busy(tx_busy),
    .tx(uart_tx_out)
);

function [7:0] hex_digit;
    input [3:0] value;
    begin
        if (value < 4'd10)
            hex_digit = 8'h30 + value;
        else
            hex_digit = 8'h41 + value - 4'd10;
    end
endfunction

// Example:
// D C=1 E=0 A=1 F=3C X=27F Y=190 H=1 P=1 M=1 W=190 R=190 O=0 Q=0 V=0 S=0
function [7:0] message_byte;
    input [6:0] index;
    begin
        case (index)
            7'd0:  message_byte = "D";
            7'd1:  message_byte = " ";
            7'd2:  message_byte = "C";
            7'd3:  message_byte = "=";
            7'd4:  message_byte = config_done_l ? "1" : "0";
            7'd5:  message_byte = " ";
            7'd6:  message_byte = "E";
            7'd7:  message_byte = "=";
            7'd8:  message_byte = config_error_l ? "1" : "0";
            7'd9:  message_byte = " ";
            7'd10: message_byte = "A";
            7'd11: message_byte = "=";
            7'd12: message_byte = camera_alive_l ? "1" : "0";
            7'd13: message_byte = " ";
            7'd14: message_byte = "F";
            7'd15: message_byte = "=";
            7'd16: message_byte = hex_digit(frame_rate_l[7:4]);
            7'd17: message_byte = hex_digit(frame_rate_l[3:0]);
            7'd18: message_byte = " ";
            7'd19: message_byte = "X";
            7'd20: message_byte = "=";
            7'd21: message_byte = hex_digit(max_pixel_count_l[11:8]);
            7'd22: message_byte = hex_digit(max_pixel_count_l[7:4]);
            7'd23: message_byte = hex_digit(max_pixel_count_l[3:0]);
            7'd24: message_byte = " ";
            7'd25: message_byte = "Y";
            7'd26: message_byte = "=";
            7'd27: message_byte = hex_digit({2'b00, max_line_count_l[9:8]});
            7'd28: message_byte = hex_digit(max_line_count_l[7:4]);
            7'd29: message_byte = hex_digit(max_line_count_l[3:0]);
            7'd30: message_byte = " ";
            7'd31: message_byte = "H";
            7'd32: message_byte = "=";
            7'd33: message_byte = hdmi_pll_lock_l ? "1" : "0";
            7'd34: message_byte = " ";
            7'd35: message_byte = "P";
            7'd36: message_byte = "=";
            7'd37: message_byte = psram_pll_lock_l ? "1" : "0";
            7'd38: message_byte = " ";
            7'd39: message_byte = "M";
            7'd40: message_byte = "=";
            7'd41: message_byte = psram_calib_l ? "1" : "0";
            7'd42: message_byte = " ";
            7'd43: message_byte = "W";
            7'd44: message_byte = "=";
            7'd45: message_byte = hex_digit({2'b00, write_lines_l[9:8]});
            7'd46: message_byte = hex_digit(write_lines_l[7:4]);
            7'd47: message_byte = hex_digit(write_lines_l[3:0]);
            7'd48: message_byte = " ";
            7'd49: message_byte = "R";
            7'd50: message_byte = "=";
            7'd51: message_byte = hex_digit({2'b00, read_lines_l[9:8]});
            7'd52: message_byte = hex_digit(read_lines_l[7:4]);
            7'd53: message_byte = hex_digit(read_lines_l[3:0]);
            7'd54: message_byte = " ";
            7'd55: message_byte = "O";
            7'd56: message_byte = "=";
            7'd57: message_byte = write_overrun_l ? "1" : "0";
            7'd58: message_byte = " ";
            7'd59: message_byte = "Q";
            7'd60: message_byte = "=";
            7'd61: message_byte = read_overrun_l ? "1" : "0";
            7'd62: message_byte = " ";
            7'd63: message_byte = "V";
            7'd64: message_byte = "=";
            7'd65: message_byte = read_word_error_l ? "1" : "0";
            7'd66: message_byte = " ";
            7'd67: message_byte = "S";
            7'd68: message_byte = "=";
            7'd69: message_byte = hex_digit({1'b0, psram_state_l});
            7'd70: message_byte = 8'h20;
            7'd71: message_byte = 8'h4B;
            7'd72: message_byte = 8'h3D;
            7'd73: message_byte = hex_digit(cam_pclk_hz_l[31:28]);
            7'd74: message_byte = hex_digit(cam_pclk_hz_l[27:24]);
            7'd75: message_byte = hex_digit(cam_pclk_hz_l[23:20]);
            7'd76: message_byte = hex_digit(cam_pclk_hz_l[19:16]);
            7'd77: message_byte = hex_digit(cam_pclk_hz_l[15:12]);
            7'd78: message_byte = hex_digit(cam_pclk_hz_l[11:8]);
            7'd79: message_byte = hex_digit(cam_pclk_hz_l[7:4]);
            7'd80: message_byte = hex_digit(cam_pclk_hz_l[3:0]);
            7'd81: message_byte = 8'h20;
            7'd82: message_byte = 8'h54;
            7'd83: message_byte = 8'h3D;
            7'd84: message_byte = hex_digit(line_period_pclk_l[15:12]);
            7'd85: message_byte = hex_digit(line_period_pclk_l[11:8]);
            7'd86: message_byte = hex_digit(line_period_pclk_l[7:4]);
            7'd87: message_byte = hex_digit(line_period_pclk_l[3:0]);
            7'd88: message_byte = 8'h20;
            7'd89: message_byte = 8'h5A;
            7'd90: message_byte = 8'h3D;
            7'd91: message_byte = hex_digit(frame_period_pclk_l[31:28]);
            7'd92: message_byte = hex_digit(frame_period_pclk_l[27:24]);
            7'd93: message_byte = hex_digit(frame_period_pclk_l[23:20]);
            7'd94: message_byte = hex_digit(frame_period_pclk_l[19:16]);
            7'd95: message_byte = hex_digit(frame_period_pclk_l[15:12]);
            7'd96: message_byte = hex_digit(frame_period_pclk_l[11:8]);
            7'd97: message_byte = hex_digit(frame_period_pclk_l[7:4]);
            7'd98: message_byte = hex_digit(frame_period_pclk_l[3:0]);
            7'd99: message_byte = 8'h0D;
            7'd100: message_byte = 8'h0A;
            default: message_byte = " ";
        endcase
    end
endfunction

always @(posedge clk or negedge resetn) begin
    if (!resetn) begin
        config_done_l <= 1'b0;
        config_error_l <= 1'b0;
        camera_alive_l <= 1'b0;
        frame_rate_l <= 8'd0;
        max_pixel_count_l <= 12'd0;
        max_line_count_l <= 10'd0;
        cam_pclk_hz_l <= 32'd0;
        line_period_pclk_l <= 16'd0;
        frame_period_pclk_l <= 32'd0;
        hdmi_pll_lock_l <= 1'b0;
        psram_pll_lock_l <= 1'b0;
        psram_calib_l <= 1'b0;
        write_lines_l <= 10'd0;
        read_lines_l <= 10'd0;
        write_overrun_l <= 1'b0;
        read_overrun_l <= 1'b0;
        read_word_error_l <= 1'b0;
        psram_state_l <= 3'd0;
        sending <= 1'b0;
        char_index <= 7'd0;
        tx_data <= 8'd0;
        tx_send <= 1'b0;
    end else begin
        tx_send <= 1'b0;

        if (send_report && !sending) begin
            config_done_l <= config_done;
            config_error_l <= config_error;
            camera_alive_l <= camera_alive;
            frame_rate_l <= frame_rate;
            max_pixel_count_l <= max_pixel_count;
            max_line_count_l <= max_line_count;
            cam_pclk_hz_l <= cam_pclk_hz;
            line_period_pclk_l <= line_period_pclk;
            frame_period_pclk_l <= frame_period_pclk;
            hdmi_pll_lock_l <= hdmi_pll_lock;
            psram_pll_lock_l <= psram_pll_lock;
            psram_calib_l <= psram_calib;
            write_lines_l <= write_lines;
            read_lines_l <= read_lines;
            write_overrun_l <= write_overrun;
            read_overrun_l <= read_overrun;
            read_word_error_l <= read_word_error;
            psram_state_l <= psram_state;
            sending <= 1'b1;
            char_index <= 7'd0;
        end else if (sending && !tx_busy && !tx_send) begin
            tx_data <= message_byte(char_index);
            tx_send <= 1'b1;
            if (char_index == 7'd100) begin
                sending <= 1'b0;
            end else begin
                char_index <= char_index + 7'd1;
            end
        end
    end
end

endmodule
