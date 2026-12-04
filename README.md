# Blackvvater

[![A forestry tyre opens a channel in a mud bank. Water reaches the orange float. The closing wipe replays the same wheel pass with the bank intact.](docs/media/cut-the-bank.webp)](https://github.com/mishra-sidhant/Blackvvater/releases/download/v0.1.0/cut-the-bank.mp4)

**Cut a rut and change the crossing for the next vehicle.** Blackvvater brings deformable mud and shallow water to Godot 4.7 Forward+. In the clip, a loaded tyre opens a channel from a 339-litre pond. Twelve seconds after the pass starts, **53.8 litres** have reached the hollow. The float has risen **5.2 cm** and the grip a game reads at the crossing has fallen from **0.63 to 0.23**. Replay the same path with the bank intact and the gauge stays dry. [Watch the 15-second recording in 1080p](https://github.com/mishra-sidhant/Blackvvater/releases/download/v0.1.0/cut-the-bank.mp4) · [See the matched trial](docs/bank-experiment.md)

## Same-shot iGPU timings at native 1080p

| Ryzen 9 9950X3D integrated Radeon, 2 CUs | Original | v0.1.0 |
| --- | ---: | ---: |
| Portable mud above its static-ground control, median | +9.03 ms | **+1.51 ms** |
| Whole forest with reflected scenery, median | 55.62 ms | **44.2 ms** |
| Whole forest with reflected scenery, 95th percentile | 62.94 ms | **44.88 ms** |

The free-play forest benchmark replays the same camera path and contacts at 1920 × 1080. Across three uncapped launches per configuration, v0.1.0 took **42.518 ms** with static ground and **44.032 ms** with interactive mud. The original control used Godot’s standard environment lighting. The release control used the same filtered outdoor sky as its interactive mud. The stills below show the same simulation frame, captured separately from timing. [Original runs](tests/radeon-1080p.json) · [v0.1.0 runs](tests/radeon-release.json) · [Benchmark method](docs/validation.md#rendering-cost) · [Motion comparison](docs/media/radeon-motion.mp4)

**[Download the runtime add-on](https://github.com/mishra-sidhant/Blackvvater/releases/latest/download/blackvvater-addon.zip)** · [Download the playable project](https://github.com/mishra-sidhant/Blackvvater/releases/download/v0.1.0/Blackvvater-v0.1.0-source.zip) · [Watch the marsh showcase](https://github.com/mishra-sidhant/Blackvvater/releases/download/v0.1.0/marsh-showcase.mp4) · [Integration guide](addons/mire/README.md)

[![Matched Radeon forest captures before and after optimization, with detail crops of wet clay and canopy reflections.](docs/media/release-comparison.jpg)](docs/media/release-comparison.jpg)

## Play it

Open [project.godot](project.godot) in **Godot 4.7.2, Forward+ with Vulkan**. Let the editor finish importing and press **F5**.

| Key | Opening scene |
| --- | --- |
| **Space** | Roll a loaded forestry tyre through the sill. Watch the water reach the orange float. |
| **R**, then **C** | Reset and replay the same wheel path with the bank intact. |
| **1** | Explore the marsh. Click for bootprints, choose **T** and drag for tyre tracks, or press **B** to drop timber. |
| **4** in free play | Return to the bank experiment. |

## Put it in a game

Copy `addons/mire` into your project and instantiate `mire.tscn`. A patch covers **10.24 × 10.24 m**. Draw an elevation map and an optional starting-water mask to place a pond beside a dry hollow. For example, an off-road game can let a leading vehicle open a channel and give the following vehicle less grip at the flooded crossing.

```gdscript
@export var bog: MirePatch3D
@export var crossing: Marker3D

func _ready() -> void:
    bog.request_water_probes(true)

func crossing_is_flooded() -> bool:
    var local := bog.to_local(crossing.global_position)
    var ground := bog.sample_surface(Vector2(local.x, local.z))
    return not ground.is_empty() and ground.water_revision > 0 and ground.depth >= 0.04

func _exit_tree() -> void:
    if is_instance_valid(bog):
        bog.request_water_probes(false)
```

The soil retains impressions for the life of the patch. Gameplay reads the bed immediately. Active water publishes snapshots at 10 Hz for subscribers. The solver sleeps when the water settles and wakes on contact. The optional collider, ground-contact adapter and buoyancy adapter use the same patch. [Contacts, sampling and integration](addons/mire/README.md)

## Distribution

The add-on ZIP contains only `addons/mire`, including its material credits and license. Build it from the project root with `python tools/package.py`. The playable forest, the wheel, the gauge and the test scenes are part of the source project.

[MIT code license](LICENSE) · [CC0 scan credits](CREDITS.md)
