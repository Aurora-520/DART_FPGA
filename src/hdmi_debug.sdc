create_clock -name sys_clk -period 37.037 -waveform {0 18.518} [get_ports {sys_clk}]
create_clock -name cam_pclk -period 16.667 -waveform {0 8.333} [get_ports {cam_pclk}]

set_input_delay -clock [get_clocks {cam_pclk}] -max 5.000 [get_ports {cam_vsync cam_href cam_data[0] cam_data[1] cam_data[2] cam_data[3] cam_data[4] cam_data[5] cam_data[6] cam_data[7]}]
set_input_delay -clock [get_clocks {cam_pclk}] -min 0.000 [get_ports {cam_vsync cam_href cam_data[0] cam_data[1] cam_data[2] cam_data[3] cam_data[4] cam_data[5] cam_data[6] cam_data[7]}]

create_generated_clock -name clk_pixel -source [get_ports {sys_clk}] -multiply_by 14 -divide_by 15 [get_nets {clk_pixel}]
create_generated_clock -name clk_psram_108 -source [get_ports {sys_clk}] -multiply_by 4 [get_nets {u_psram_framebuffer/clk_psram_108}]
create_generated_clock -name clk_out -source [get_ports {sys_clk}] -multiply_by 2 [get_nets {u_psram_framebuffer/clk_out}]

set_clock_groups -asynchronous -group [get_clocks {cam_pclk}] -group [get_clocks {clk_pixel}] -group [get_clocks {sys_clk clk_psram_108 clk_out}]

# Sticky diagnostic status is deliberately sampled through a two-flop
# synchronizer. Only the asynchronous input to stage zero is excluded.
set_false_path -to [get_regs {u_system_diagnostics/read_word_error_0_s0}]
