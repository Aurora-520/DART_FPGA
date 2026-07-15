# DART FPGA

Tang Nano 9K FPGA design for an OV9281 RAW8 camera, PSRAM frame buffering,
and 640x480 HDMI output.

This repository currently contains the V2 low-level architecture. Spot/light
detection is intentionally not implemented yet; the current focus is camera
capture timing, clock-domain crossings, PSRAM scheduling, and stable frame
publication.

## Current status

- OV9281 measured pixel clock: 56.25 MHz
- Camera timing constraint: 60 MHz
- Post-PnR camera Fmax: 62.144 MHz
- Worst normal setup slack: +0.575 ns
- Worst hold slack: +0.486 ns, zero hold violations
- PSRAM clocks: 108 MHz memory clock, 54 MHz user clock
- PSRAM line write completion publishes a frame only after line 399 is done
- Frame ownership uses toggle/ack bundled-data CDC handshakes
- Hardware regression of this V2 bitstream is still pending

See [docs/architecture-v2.md](docs/architecture-v2.md) for the design details
and [reports/2026-07-15](reports/2026-07-15) for the associated build reports.

## Build

Required tool: Gowin EDA Education V1.9.11.03.

```powershell
gw_sh build_architecture_v2.tcl
```

The project entry point is `camera_hdmi_architecture_v2.gprj`.

## Hardware

- FPGA board: Tang Nano 9K
- Sensor: OV9281 DVP, monochrome RAW8
- Display: 640x480 HDMI
- External frame storage: onboard PSRAM

