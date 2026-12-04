# Marsh simulation and rendering measurements

These measurements use the free-play marsh. From the opening bank experiment, press **1** to explore it or open `demo/blackwater.tscn` with **F6**. Integrated GPUs select the economy surface and 64² water. `demo/blackwater_economy.tscn` selects the same tier on a discrete GPU. [Interactive bank experiment](../README.md) · [Radeon matched stills](media/radeon-comparison.jpg) · [1080p motion comparison](media/radeon-motion.mp4)

| Control | Action |
| --- | --- |
| Left click | Press an alternating boot into the mud |
| F / T / S | Select boot, tyre or splash. Drag the left button to roll a loaded tyre |
| B | Drop a piece of timber into the pool |
| R | Toggle raindrop impacts |
| 1 / 2 / 3 | Select bank, mud close-up or overhead camera |
| Right drag / wheel / arrow keys | Orbit, zoom or pan |
| H | Show or hide the controls |

The portable scene, pressure-contact adapter and buoyancy adapter are in `addons/mire`. Extract the zip at the root of a Godot project. The example map, trees and cinematic reflection viewport belong to the showcase. [Integration and data formats](../addons/mire/README.md)

## Ground and water

A 512² CPU height field records permanent deformation. Load divided by contact area determines pressure. Moisture, contact width and an authored yield pressure determine sinkage. Boots have an arch, heel and tread. A tyre pushes most displaced mud sideways, and a previously raised shoulder receives less of the next deposit. The volume ledger tracks the fraction lost to pore compaction. The same height changes drive gameplay queries, the visible mesh and the optional ground collider.

The 128² water grid stores depth and suspended silt. Each shared edge has one signed momentum. A flux pass determines how much the upstream cell can send. A gather pass moves that water and its suspended load into the neighbouring columns. Changing the bed changes free-surface elevation without inventing water. On shore, this lets a freshly opened rut fill from an adjacent pool. Suspended silt decays as it settles. Shorter capillary rings and ripples driven by wind are optical detail.

One opaque surface shades exposed soil, wet film and open water. Scanned roughness and relief control the highlights around clods. Water depth controls how much of the bed appears through the tannin and suspended silt. The showcase renders the reflected trees and timber into a 768-pixel-wide texture at full quality. The economy tier uses a 576-pixel-wide antialiased reflection with 8% overscan. It reprojects the previous capture, refreshes as translation introduces parallax, and updates moving timber up to 12 times per second. Camera cuts refresh immediately. The portable patch uses the host environment’s reflections.

## Physics checks

The checks read back the solver’s floating-point fields from the graphics device. Gameplay checks instantiate the free-play marsh. The opening bank experiment has a separate [gravity-only control and result](bank-experiment.md).

| Check | Measurement |
| --- | --- |
| Still water over the irregular bed | 2.836 m³, zero measured depth change across 75 steps |
| Loaded plate on the shoreline | 9.31 cm of sinkage. After an explicit splash, the previously dry contact cell held 8.83 cm of water two seconds later |
| Closed-basin water accounting | Absolute volume drift below 0.00000004 m³ during the bank test. Every depth was nonnegative |
| Two widths and five loads per width | Maximum plate-depth error against the authored law below 0.00002 mm |
| Propagating gravity waves | 0.668 m/s at 5 cm depth and 1.354 m/s at 20 cm. The respective shallow-water predictions are 0.700 and 1.401 m/s |
| Standing wave, 16 cells per wavelength | Measured period 0.927 s, within 0.5% of the damped discrete prediction |
| 1.61 m rolling tyre stroke | 47 loading events cut an 11.95 cm rut and raised a 9.18 cm maximum shoulder. Soil volume residual below 0.000000001 m³ |
| Rendered ground | The GPU atlas and authoritative CPU height field matched at every texel in the shore test |
| Gameplay | Pointer hit tests, repeated loading, four-probe log flotation, rigid-body pressure contact and settled-solver sleep are exercised in the included tests |

The coefficients reproduce the intended game response. Field or laboratory calibration would be needed to predict a particular soil. The 8 cm collision grid smooths features that remain visible in the 2 cm soil field.

The packaged add-on was imported in a separate project with two economy patches. The patches shared their meshes and retained independent soil. On a translated, yawed patch with a raised water datum, a boot depressed the surface by 6.55 cm and asynchronous water probes continued after the other patch was removed. Launch and shutdown checks covered in-flight GPU readbacks. The activity probe uses a named method to handle a pending readback safely at shutdown in Godot 4.7.2. [Upstream readback issue](https://github.com/godotengine/godot/issues/124674)

The v0.1.0 runtime ZIP also passed three clean extractions, two with headless editor import and one with Vulkan editor import. All three ran the two-patch test on Vulkan, shared rest geometry, kept each patch’s deformation independent, and measured 3.48 cm of water crossing a starting-mask boundary. Recompiling the three GLSL kernels produced the same SPIR-V as the shipped resources. [Standalone import check](../tests/portable.gd)

## Rendering cost

The benchmark uses an uncapped, always-rendering viewport with temporal anti-aliasing and checks that the full-resolution image changes as the camera moves. The configurations share the same scene lights, postprocessing and forest. The current Radeon comparison also controls for the sky filter. A static terrain reference uses 64 near-mesh divisions per side and simple lit soil and water. A second reference keeps the patch’s dense geometry and initial displacement and uses the same simple shading. These two references separate the cost of adopting the whole patch from the cost of adding its material and physics to already-detailed ground. [Earlier prototype run summaries, including GPU timings and 99th percentiles](../tests/measurements.json)

### Integrated Radeon at native 1080p

#### v0.1.0 release check

The release candidate ran in three balanced rounds on the Ryzen 9 9950X3D’s two-CU integrated Radeon. Each launch warmed up for 180 frames and measured 360 uncapped frames. All nine accepted launches used Forward+, Vulkan, native 1920 × 1080 and the same free-play forest. Runs that overlapped another Godot job on the Radeon were discarded.

| Release configuration | Median whole frame | 95th percentile | 99th percentile |
| --- | ---: | ---: | ---: |
| Static terrain, matched sky | 42.518 ms | 43.178 ms | 43.404 ms |
| Portable interactive patch | 44.032 ms | 44.554 ms | 45.440 ms |
| Showcase with reflected scenery | 44.205 ms | 44.877 ms | 51.290 ms |

The portable increment was **1.514 ms**. The three within-round differences were 1.472, 1.514 and 1.509 ms. The 1 ms target remains 0.514 ms away on this hardware and shot. The original showcase took 55.618 ms, giving a 20.5% reduction in whole-frame time. [Release raw runs](../tests/radeon-release.json) · [Matched original and release](media/release-comparison.jpg) · [Native release frame](media/radeon-release.png)

To repeat the three rounds on this machine, run `python tools/compare_mud.py --godot godot --gpu-index 1 --output .godot/radeon-check.json` from the project root. Select the corresponding adapter index on another machine. For the matched frame, use the active workload, 64² economy surface, 1920-pixel capture width, `--fixed-fps 60` and `--samples=160`. The comparison figure uses the original native still and that new render. [Figure source](../tools/compare_frames.py)

#### Original optimization study

The Ryzen 9 9950X3D's two-CU Radeon ran Godot 4.7.2 Forward+ on Windows driver 32.0.13018.6. The optimized portable patch added **1.50 ms** over static ground using the same optimized outdoor lighting. Individual run differences ranged from 1.47 to 1.71 ms. The original portable patch added 9.03 ms over its conventional static terrain control. [Run data, hardware and methodology](../tests/radeon-1080p.json)

| Same 1920 × 1080 forest | Median whole frame, ms | 95th percentile, ms | 99th percentile, ms |
| --- | ---: | ---: | ---: |
| Original conventional static terrain | 45.80 | 47.75 | 48.11 |
| Original portable patch | 54.83 | 57.28 | 57.88 |
| Original showcase with reflected scenery | 55.62 | 62.94 | 64.73 |
| Static terrain under the optimized sky | 42.59 | 43.28 | 44.31 |
| Optimized portable patch | 44.08 | 45.55 | 46.51 |
| Optimized showcase with reflected scenery | 44.33 | 46.41 | 51.56 |

Each principal figure is the median of three 360-frame runs after 180 warm-up frames. The challenge included 18 boot presses, 12 splashes and 360 fixed water steps per run. All modes use the same forest, camera path, native resolution, TAA, scene lights and postprocessing. The two static controls distinguish the cost of the interactive material from the extra work in Godot’s general environment-lighting path. The latter remains available for projects with local reflection probes or GI. In one additional run using that path, the current portable patch took 48.70 ms for the whole frame.

With live reflected scenery, the opening shot improved from **55.62 to 44.33 ms** at the median, a 20.3% reduction in frame time. The reflection viewport refreshed 13 times in the new 360-frame camera path and 61 times in the original. Refreshes still contribute to the 99th percentile. The portable solver took 0.012 ms at the GPU median and updating the material fields took 0.052 ms. On the CPU, a median contact frame took 0.645 ms.

The comparison stills show simulation frame 160 of the same seeded sequence. The motion wipe combines 150 corresponding frames from each renderer. The five seconds play at 30 fps. All timings above come from separate uncapped runs without capture readbacks. [Before/after comparison and native details](media/radeon-comparison.jpg) · [Full-resolution original](media/radeon-before.png) · [Full-resolution optimized](media/radeon-after.png) · [Moving comparison](media/radeon-motion.mp4)

A smaller mesh alone brought the portable run to 52.09 ms. Packing the scans and caching surface normals brought it to 49.45 ms. A vertex-lit trial reached 46.42 ms, but it produced triangular highlights on the shore. The released shader keeps direct lighting and shadows per pixel. A shared, roughness-filtered HDR sky and a cached two-centimetre ground field carry the rest of the shading work. Trial timings are included in the run data.

The material checks measured 0.113 mm maximum cached tread-height error and 0.296 mm water-elevation error in the sampled contact region over a raised datum. The sharp and diffuse cubemap filters both preserved the constant HDR test values. The isolated package test checks independent contacts and shared geometry after removing one of two patches.

### NVIDIA RTX 5070 Ti at 1080p

Godot 4.7.2 ran on an AMD Ryzen 9 9950X3D with NVIDIA driver 621.40. Each full-quality configuration ran twice for 2,400 measured frames in opposite orders, following 180 warm-up frames.

| Configuration | Median wall frame, ms | 95th percentile, ms |
| --- | ---: | ---: |
| Conventional static terrain | 0.987 | 1.263–1.301 |
| Simple shading, same displaced geometry as the full patch | 1.084–1.087 | 1.367–1.421 |
| Full portable patch with contacts and splashes | 1.279–1.283 | 1.588–1.638 |
| Showcase planar reflection with simulation frozen | 1.276–1.281 | 1.675–1.685 |
| Full showcase with active physics and planar reflection | 1.286–1.287 | 1.674–1.689 |
| Earlier economy portable patch, single run | 1.121 | 1.455 |

The full portable patch added **0.292–0.296 ms** to median frame time over conventional static terrain and **0.192–0.199 ms** over the same displaced geometry. The active showcase added **0.299–0.300 ms** over static terrain. Each active run took one 60 Hz physics step per rendered frame, pressed a boot every 20 frames and added a splash every 30. Each showcase run refreshed the planar reflection 400 times.

CPU submission for the full portable patch measured 0.014 ms at the median across all frames. Its contact frames took 0.508–0.516 ms at the median. The full water solver took 0.017–0.018 ms at the 95th percentile on the GPU. These isolated solver times exclude material shading.

### Earlier Radeon measurements at 1080p and 720p

The Ryzen 9 9950X3D’s integrated Radeon ran Forward+ with Windows driver 32.0.13018.6. Runs lasted 360 measured frames after warm-up. At 1080p the static, simple and economy configurations ran twice in opposite orders. The full-quality calibration and the 720p figures each use one run. Both portable settings used a 64² water grid here, isolating the change in surface rendering.

| Configuration | Median wall frame, ms | 95th percentile, ms |
| --- | ---: | ---: |
| 1080p conventional static terrain | 45.719–45.754 | 47.612–47.680 |
| 1080p simple shading, economy geometry | 49.035–49.084 | 50.153–50.320 |
| 1080p economy portable patch | 54.781–54.816 | 57.273–57.388 |
| 1080p full-quality portable patch | 69.643 | 72.397 |
| 720p conventional static terrain | 31.899 | 32.735 |
| 720p economy portable patch | 36.749 | 37.842 |

At 1080p the economy surface saved about 14.8 ms per frame against full quality. It added **9.062 ms** compared with conventional static terrain. At 720p its additional cost over conventional terrain was **4.850 ms**. The reeds, foliage, lighting and postprocessing already took 31.899 ms together with static terrain at 720p. The comparison image shows full quality on the left and economy on the right. [Compare the three camera views](media/quality-tiers.jpg)

These are steady-state measurements of one visible patch in this scene. Startup, shader compilation, display presentation, optional collider rebuilds and asynchronous buoyancy probes are outside the measured workload. Active simulation, contact loading, shoreline shading and foliage are included.

## Research and assets

- Pavel Zagrebelnyy’s MudRunner breakdown shows how a shipped driving game concentrates terrain detail near the vehicle. Su and colleagues demonstrate a two-phase height-field model that exchanges momentum between sand and water. Blackvvater uses local soil loading, a moving water surface and transported silt. A user who needs an eroding earth dam or migrating granular bed would need the additional solid-phase dynamics described in the paper. [MudRunner developer breakdown](https://www.gamedeveloper.com/programming/mud-and-water-of-spintires-mudrunner) · [Real-time Height-field Simulation of Sand and Water Mixtures](https://kuiwuchn.github.io/rtsw.html)
- The open Godot snow example illustrates deformable ground. Iconoclast’s published Surface FX description also covers banked channels and rain entering tracks. SideFX’s material point solver handles detached chunks of soil and liquid. For this project, two height fields keep the work bounded as impressions accumulate and let gameplay query a bootprint immediately. [Godot snow project](https://github.com/Flynsarmy/gd-snow-project) · [Interactive Surface FX](https://iconoclaststudios.itch.io/interactive-surface-fx-footprints-snow-ground-deformation-for-godot-4) · [SideFX material point method](https://www.sidefx.com/docs/houdini/mpm/overview.html)
- Sumner, O’Brien and Hodgins modelled deformed ground using a height field, material displacement and local redistribution. Project Chrono’s SCM documentation relates contact width and pressure to sinkage. Blackvvater uses those principles in an original contact implementation with an explicit compaction ledger. [Animating Sand, Mud, and Snow](https://arxiv.org/abs/2302.08683) · [Project Chrono terrain models](https://api.projectchrono.org/vehicle_terrain.html)
- Mei, Decaudin and Hu describe a GPU virtual-pipe transport model. Matthias Müller demonstrates the tradeoffs of height-field water and rigid-body displacement. The existing Godot BeachSandbox project provided a comparison for a continuously running shoreline solver. The swamp uses a closed basin with wet/dry flux limiting, sleep and optional readbacks. [Mei et al.](https://doi.org/10.1109/PG.2007.15) · [Müller’s height-field water notes](https://matthias-research.github.io/pages/tenMinutePhysics/20-heightFieldWater.pdf) · [Godot BeachSandbox](https://github.com/kanaworksai-hue/beach-sandbox)
- Sébastien Lagarde’s investigation of wet materials informed the damp soil, thin film and puddle response. Mark Finch’s water-rendering work informed the split between resolved surface motion and fine normals. [Physically based wet surfaces](https://seblagarde.wordpress.com/2013/04/14/water-drop-3b-physically-based-wet-surfaces/) · [Effective Water Simulation from Physical Models](https://developer.nvidia.com/gpugems/gpugems/part-i-natural-effects/chapter-1-effective-water-simulation-physical-models)
- Poly Haven’s Brown Mud 02 and Mud Forest supply the ground. Autumn Forest 03 supplies sky radiance. The scanned stump, fallen log, fern fronds and willow bark provide the bank detail. The stump and log were reduced to approximately 7,800 and 6,400 triangles. The fern uses the original separate opacity map. Source downloads are verified against the publisher’s manifest. [Mud](https://polyhaven.com/a/brown_mud_02) · [Forest floor](https://polyhaven.com/a/mud_forest) · [Panorama](https://polyhaven.com/a/autumn_forest_03) · [Stump](https://polyhaven.com/a/tree_stump_01) · [Log](https://polyhaven.com/a/dead_tree_trunk_02) · [Ferns](https://polyhaven.com/a/fern_02) · [Willow bark](https://polyhaven.com/a/bark_willow_02) · [CC0 terms](https://polyhaven.com/license)

Claude Code ran Fable 5.2 at Max for design, numerical and visual review. The numerical review informed the standing-wave test and shared signed face momentum. For the Radeon revision, it compared the original Godot capture with successive candidates. Ripple distortion, reflection-edge antialiasing, contact shading and clay roughness were revised against those frames. The benchmarks and physics readbacks were collected by Godot.

The sky filter uses GGX importance sampling for glossy reflections, cosine sampling for diffuse irradiance and a split-sum approximation when shading the wet film. All three are evaluated against the scene's HDR panorama. The flow and contact solver runs independently of this filter. [Real Shading in Unreal Engine 4](https://cdn2.unrealengine.com/Resources/files/2013SiggraphPresentationsNotes-26915738.pdf) · [Filament's physically based shading models](https://google.github.io/filament/main/filament.html) · [Godot spatial shader lighting](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html)

## Reproduce

Run from the project root with the Godot executable available as `godot`. Importing assets requires an initial editor import. The performance runner verifies that two full-resolution output images differ.

```powershell
godot --rendering-driver vulkan --import
godot --rendering-driver vulkan --audio-driver Dummy --fixed-fps 60 --script res://tests/bank_cut.gd
godot --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tests/physics.gd
godot --rendering-driver vulkan --audio-driver Dummy --fixed-fps 60 --script res://tests/gameplay.gd
godot --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tests/benchmark.gd -- --mode=terrain --samples=2400
godot --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tests/benchmark.gd -- --mode=plain --samples=2400
godot --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tests/benchmark.gd -- --mode=core --samples=2400
godot --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tests/benchmark.gd -- --mode=frozen --samples=2400
godot --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tests/benchmark.gd -- --mode=active --samples=2400
godot --gpu-index 1 --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tests/benchmark.gd -- --mode=terrain_probe --grid=64 --economy --width=1920 --samples=360
godot --gpu-index 1 --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tests/benchmark.gd -- --mode=core --grid=64 --economy --width=1920 --samples=360
godot --gpu-index 1 --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tests/benchmark.gd -- --mode=active --grid=64 --economy --width=1920 --samples=360
godot --gpu-index 1 --rendering-driver vulkan --audio-driver Dummy --disable-vsync --script res://tests/benchmark.gd -- --mode=core --grid=64 --economy --width=1280 --samples=360
godot --rendering-driver vulkan --audio-driver Dummy --fixed-fps 60 --script res://tests/capture.gd -- --film --out=.godot/film
python tools/encode.py .godot/film .godot/marsh-showcase.mp4
```

For the matched still, use the last command with `--fixed-fps 60` before `--script` and set `--samples=160 --capture=C:/path/to/shot.png` after the argument separator. For motion, use `--samples=300 --frames-out=C:/path/to/frames` with the same fixed timestep. The recorder saves every second simulated frame. Time the uncapped runs separately because image readback and encoding stall the frame.

The checked-in assets run directly. To rebuild the scans, `tools/prepare.py` uses Python, Pillow, NumPy and SciPy, followed by `blender --background --factory-startup --python tools/timber.py`. Encoding the optional film uses Pillow and PyAV.

The add-on includes editable GLSL and compiled Godot resources for its flow, material-field and sky-filter kernels. To verify the bytecode or rebuild it after editing a `.comp` file, run `godot --rendering-driver vulkan --script res://tools/compile_water.gd`. The build compares the compiled SPIR-V with the shipped program before rewriting a resource. [Godot RDShaderFile](https://docs.godotengine.org/en/stable/classes/class_rdshaderfile.html)
