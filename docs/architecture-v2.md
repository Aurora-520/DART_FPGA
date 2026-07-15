# OV9281 HDMI Architecture V2

## Data path

1. `ov9281_controller` initializes the sensor over SCCB.
2. `camera_capture` samples DVP data on the falling edge of `cam_pclk` and
   produces RAW8 pixel, line, and frame coordinates.
3. `psram_framebuffer` writes a complete 640x400 image through ping-pong line
   buffers into one of three PSRAM frame regions.
4. The PSRAM arbiter reads display lines into a second pair of line buffers.
5. `svo_hdmi` generates 640x480 timing and TMDS output.

No spot/light detection logic is present in this revision.

## Clock domains

| Domain | Frequency | Purpose |
| --- | ---: | --- |
| `sys_clk` | 27 MHz | configuration and reference clock |
| `cam_pclk` | measured 56.25 MHz, constrained 60 MHz | camera capture |
| `clk_out` | 54 MHz | PSRAM user interface and arbiter |
| `clk_psram_108` | 108 MHz | PSRAM memory interface |
| `clk_pixel` | 25.2 MHz | HDMI pixel pipeline |

The camera, PSRAM user, and HDMI pixel domains are treated as asynchronous.

## Camera write timing

The camera capture registers, line-buffer pipeline, and inferred-RAM writes
all run on the falling edge of `cam_pclk`.

Pixel data and RAM address are registered one cycle ahead. An 8-bit one-hot
write-enable selects the A/B ping-pong buffer and bank 0..3. The inferred RAM
write port is driven only by these registered signals, removing the previous
falling-edge-to-rising-edge half-cycle decode path.

## Request payloads

Camera write requests carry:

- frame number
- line number
- A/B write-buffer selection

HDMI read requests carry:

- frame number
- line number

The request and payload remain stable until acknowledgement. The `clk_out`
arbiter synchronizes the request and payload, then latches the complete payload
when it accepts the request in `S_IDLE`. All burst addresses use these latched
values for the lifetime of the transaction.

## Frame completion

VSYNC only selects the next writer buffer. It does not publish a completed
frame.

When PSRAM reaches `S_WRITE_DONE` for line 399, the arbiter stores the completed
frame number. One `clk_out` cycle later it toggles a request to the HDMI pixel
domain. The payload is held until the acknowledge toggle returns.

The pixel domain records the latest completed frame. At the start of an HDMI
frame it changes the reader-frame payload, waits one pixel cycle, and toggles a
second request to the camera domain. The camera acknowledges ownership before
that reader-frame update can be replaced.

## Current timing

Gowin EDA Education V1.9.11.03, GW1NR-LV9QN88PC6/I5:

| Clock | Constraint | Actual Fmax |
| --- | ---: | ---: |
| `sys_clk` | 27.000 MHz | 45.964 MHz |
| `cam_pclk` | 59.999 MHz | 62.144 MHz |
| `clk_pixel` | 25.200 MHz | 32.151 MHz |
| `clk_out` | 54.000 MHz | 59.417 MHz |

Worst normal setup slack is +0.575 ns. Worst hold slack is +0.486 ns with zero
hold violations. Resource use is 61% logic, 32% registers, 76% CLS, and 10 of
26 BSRAM blocks.

## Known issues

- PnR still emits `PR1014` because the board-fixed camera PCLK pin uses generic
  clock routing (`cam_pclk_d`). Hardware sampling-margin testing is required.
- The timing summary lists 20 setup violations. They are recovery checks on
  reset paths inside the generated PSRAM IP from `sys_clk` to
  `clk_psram_108`; the worst recovery slack in this build is -4.650 ns. These
  paths have not been hidden with a false-path constraint.
- The V2 bitstream has compiled successfully but has not yet completed SRAM,
  cold-start, and UART hardware regression.

