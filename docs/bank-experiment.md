# Does the rut change where water can go?

The opening scene gives a finite pond and an empty hollow a common mud bank. Both basin floors lie below the pond's starting water level. A painted mask fills the upstream basin at startup. Gravity can subsequently carry its water across any open route.

Press **Space** for the loaded pass. Reset with **R** and press **C** for the control. The two runs share the map, starting water, camera, wheel path, float and elapsed time. The control skips the pressure stamps. The loaded pass applies 24.5 kN over a 0.70 × 0.37 m tyre footprint. Water receives no rain, injected volume, contact impulses or float-entry splashes. The survey float is a vertical-guide rigid body with buoyancy and gravity.

| Result, 12 seconds after pressing the key | Bank intact, 64² | Loaded tyre, 64² | Loaded tyre, 128² |
| --- | ---: | ---: | ---: |
| Initial pond | 339.23 L | 339.23 L | 341.54 L |
| Water reaching the downstream region | 0.00 L | 53.81 L | 55.55 L |
| Water transferred from originally wet columns to originally dry ground | 0.00 L | 103.34 L | 105.51 L |
| Depth reported at the survey float | 0.00 cm | 6.17 cm | 6.12 cm |
| Float rise | 0.00 cm | 5.19 cm | 5.11 cm |
| First 4 cm gameplay event | — | 8.85 s | 8.97 s |
| Gameplay traction at the gauge, starting at 0.6315 | 0.6315 | 0.2300 | 0.2300 |

The wheel parks at 4.05 s. Its route lowers the measured sill from 3.58 cm above the initial waterline to 14.88 cm below it. The 64² control registered zero change in every water column during the five-second lead-in and zero downstream gain over the full replay. The 128² control also remained dry.

Soil bearing strength comes from the authored pressure–sinkage law and original grade relative to the water datum. The arriving water changes surface wetness, grip and buoyancy. Each 10.24 m square patch has a closed boundary. The wheel in this experiment follows a prescribed path so the two passes can be compared.

“Downstream” counts every solver column centred at or beyond local **x = 0.48 m**. The larger transfer includes the newly opened channel and other initially dry cells. Grid resolution changes the area-averaged starting bed, hence the small variation in initial pond volume. The GPU column and the public depth query agree within 1.3 mm at the float in each recorded run. The numerical values come from Godot, independently of the movie encoder. [64² run](../tests/bank-64.json) · [128² run](../tests/bank-128.json)

## Reproduce

From the project root, use the Vulkan editor to import the assets. Each test runs the same playable scene twice and exits with an error if the closed-water budget, dry control, bed deformation, depth signal, grip change or float response fails.

```powershell
godot --rendering-driver vulkan --import
godot --rendering-driver vulkan --audio-driver Dummy --fixed-fps 60 --script res://tests/bank_cut.gd
godot --rendering-driver vulkan --audio-driver Dummy --fixed-fps 60 --script res://tests/bank_cut.gd -- --grid=128
```

Add `-- --frames=res://.godot/bank-film` to the first trial command for both native 1080p passes. Each contains 390 frames at 30 fps plus the exact 12-second endpoint. `python tools/film_bank.py .godot/bank-film .godot/bank.mp4 .godot/bank.webp` encodes the 13 seconds of motion followed by a two-second hold and wipe between the matched endpoint frames. Encoding uses Pillow and PyAV. The wheel motion, depth, grip and float-lift readouts all come from the game. [Recorded comparison](media/cut-the-bank.mp4)

The two trials in the table and the recording ran on an RTX 5070 Ti with Godot 4.7.2 Forward+ on Windows. The recording uses the economy surface and the 64² water grid. An independent 64² run on the Ryzen 9 9950X3D’s integrated Radeon also delivered 53.81 litres, measured 6.17 cm at the float, and kept the control dry. The largest absolute change in total water volume across all three loaded runs was below 0.000000022 m³. The Radeon frame-time study times the separate free-play forest without capture readbacks. [Radeon gameplay trial](../tests/bank-radeon-64.json) · [Radeon benchmark](validation.md#integrated-radeon-at-native-1080p)
