module uart_tx #(
    parameter integer CLK_HZ = 27000000,
    parameter integer BAUD = 115200
) (
    input wire clk,
    input wire resetn,
    input wire [7:0] data,
    input wire send,
    output wire busy,
    output wire tx
);

localparam integer CLKS_PER_BIT = CLK_HZ / BAUD;

reg [15:0] baud_count;
reg [3:0] bit_count;
reg [9:0] shift_reg;
reg busy_r;

assign busy = busy_r;
assign tx = busy_r ? shift_reg[0] : 1'b1;

always @(posedge clk or negedge resetn) begin
    if (!resetn) begin
        baud_count <= 16'd0;
        bit_count <= 4'd0;
        shift_reg <= 10'h3FF;
        busy_r <= 1'b0;
    end else if (!busy_r) begin
        baud_count <= 16'd0;
        bit_count <= 4'd0;
        if (send) begin
            shift_reg <= {1'b1, data, 1'b0};
            busy_r <= 1'b1;
        end
    end else if (baud_count == CLKS_PER_BIT - 1) begin
        baud_count <= 16'd0;
        if (bit_count == 4'd9) begin
            bit_count <= 4'd0;
            shift_reg <= 10'h3FF;
            busy_r <= 1'b0;
        end else begin
            bit_count <= bit_count + 4'd1;
            shift_reg <= {1'b1, shift_reg[9:1]};
        end
    end else begin
        baud_count <= baud_count + 16'd1;
    end
end

endmodule
