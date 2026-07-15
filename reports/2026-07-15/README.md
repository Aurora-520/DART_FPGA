# V2 Build Reports - 2026-07-15

These reports were generated after the camera timing fix and PSRAM frame
completion handshake refactor.

| File | Contents |
| --- | --- |
| `gwsynthesis.log` | RTL parsing, RAM extraction, and synthesis flow |
| `pnr.log` | placement, routing, bitstream generation, and PR1014 warning |
| `resource_report.txt` | post-PnR resource usage and pin summary |
| `timing_report.html` | complete post-PnR timing analysis |
| `timing_paths.txt` | machine-readable timing path data |

Key results:

- `cam_pclk`: 62.144 MHz Fmax for a 59.999 MHz constraint
- normal setup TNS: 0
- hold TNS: 0
- worst reported normal setup slack: +0.575 ns
- worst hold slack: +0.486 ns
- remaining 20 summary violations: generated PSRAM IP recovery paths
- only PnR warning: `PR1014 cam_pclk_d` generic clock routing

