# MirePatch3D

Copy the `addons/mire` directory into a Godot 4.7 project and instantiate `mire.tscn` under a Node3D. Forward+ with Vulkan runs the shallow-water compute shader. The patch draws its own surface and uses the host scene’s lights and environment. The demo’s trees, reflected-camera viewport and cinematography live outside this directory.

The patch covers 10.24 × 10.24 metres around its local origin. Use unit scale and keep local Y upright. Position and yaw are supported. The default patch is a uniform shallow pool. Set `elevation_map`, `elevation_range`, `landscape_span` and `water_level` before adding the instance to the tree. Enable `draw_surroundings` for a static apron outside the interaction area. Use a sky with radiance detail for reflections.

The three compute kernels ship as compiled Godot `RDShaderFile` resources, with matching GLSL `.comp` sources in the `shaders` directory. The editor can import the add-on from a clean checkout. The Vulkan driver creates its device pipelines when the patch runs.

To place a finite pond upstream of a dry depression, supply an optional `initial_water_mask` before the node enters the tree. It uses the elevation map's UVs. A red channel value of at least 0.5 fills that water column up to `water_level`. Dark pixels start empty, including ground below the datum. The solver can flow across the mask boundary from the first tick. Without a mask, all columns below the datum start filled.

## Putting a contact into the ground

```gdscript
var local := mire.to_local(world_contact)
var xz := Vector2(local.x, local.z)
mire.footprint(xz, heading_radians, true, 790.0)
mire.press_contact(xz, heading_radians, Vector2(0.22, 0.32), 3200.0, mire.Soil.Shape.WHEEL, 0.6)
var surface := mire.sample_surface(xz)
```

Call either contact function for the relevant object. A zero heading points toward local −Z. Footprint dimensions are full width and length in metres. Load is normal force in newtons. Slip ranges from −1 to 1 and biases the displaced material toward a shoulder. The functions return true when they change the soil. A repeat at the same pose and load stops at the previous yield depth. The entire contact and its displaced rim must fit on the patch.

For slow excavation, pass `false` as the last argument to `press_contact` to suppress its direct water impulse. The bed still moves and the water solver wakes. The bank-cut demo uses this option and disables `entry_splash` on its buoyant gauge.

In a seeded basin, `sample_surface(xz).wetness` and `.traction` respond to water arriving in an isolated hollow. A vehicle controller can use the traction coefficient for grip. The rigid-body ground contact adapter uses wetness for viscous drag and pull-out adhesion.

- `sample_surface(xz)` returns local bed and water heights, depth, local normal, compaction, traction and water probe revision. It returns an empty dictionary outside the patch. Ground queries are immediate. Call `request_water_probes(true)` while dynamic water heights are needed and balance it with `false` when finished. Active water publishes snapshots at 10 Hz, with additional asynchronous readback latency. Before a live snapshot, a seeded patch uses its initial wet footprint and an unmasked patch uses the water datum.
- `splash(xz, radius_m, speed_m_s)` transfers horizontal momentum to wet cells and raises a local silt cloud. Short capillary rings supplement the water grid in the material.
- For rigid bodies, call `enable_collision()` once to build the patch’s sixteen height-map tiles. Collision samples are 8 cm apart. Attach `MireGroundContact3D` directly below a RigidBody3D, place it at the sole or tread, assign `patch`, and set its share of the load. It supplies pressure, tangential drag and limited pull-out adhesion. The collider provides normal support. The adapter enables ground collision on first use.
- Attach `MireBuoyancy3D` below a RigidBody3D and assign its patch, body-local probe positions, total displacement and draft. It applies buoyancy and velocity-dependent drag at those positions. The showcase log uses four probes. For objects that can reach the bottom, enable ground collision as well.

## Terrain input and cost

The linear RGBA8 elevation map encodes a 16-bit unsigned height across R and G, high byte first. It spans `landscape_span` metres in both dimensions. B is the local litter mix and A controls duckweed shelter. Import this data texture losslessly with 3D compression detection and alpha-edge fixing disabled. The demo’s `basin.png` and its import settings are an example.

The CPU stores a 512² ground field at 2 cm spacing. Each press sends only the changed 32² tiles to the rendered ground atlas. Native mip generation averages the changed soil into 128² water columns, or 64² on the lower setting. The active solver advances at 60 Hz with two full-grid compute passes per step. Three consecutive quiet checks put the water to sleep. A fresh or settled patch stops its physics callback after the last visible ring. The base material uses one opaque draw for the active ground and water and three distance-based mesh resolutions. The optional apron adds one draw.

For integrated graphics, set `economy_surface = true` and `water_resolution = 64` before adding the patch. The three meshes use 64, 32 and 16 divisions per side. Each bakes its rest elevation, normal and terrain masks once. A 512² texture preserves two-centimetre tread slopes when a contact changes the soil. A 384² texture resolves water slopes, wet edges and short capillary rings. The pixel shader combines these fields with scanned clay and litter, including the varying roughness of the water film. The full tier uses 384 near divisions for steeper tread silhouettes in close-ups.

Under a static HDR panorama, the economy tier filters the host sky into a shared cubemap at startup. The sharp end preserves reflected trunks, the middle levels integrate GGX roughness, and the diffuse end integrates the hemisphere. Godot still lights the patch per pixel with the scene's directional and local lights and their shadows. Call `refresh_environment()` after changing the panorama, its rotation or energy. Pass an `Environment` for an explicit override. Set `panorama_lighting = false` when the patch should receive local reflection probes, VoxelGI or lightmaps. A procedural sky, screen-space reflections, SSIL, SDFGI and physical light units select the engine lighting path automatically.

At 64², the solver and ground atlas use about 2.24 MiB per patch. The economy surface fields add 3.13 MiB. The filtered HDR cubemap adds 4.00 MiB per distinct panorama and is released when the last patch using it leaves. At 128² the solver and ground atlas use about 2.95 MiB. These figures exclude driver overhead, meshes, scans, optional collision and water readback. Instances share scans and matching rest meshes. Projects that export individually selected resources should include `addons/mire/art` so both quality tiers' runtime-loaded textures are available.

The single-height surface suits shallow marshes, puddles and gameplay ruts. Each patch conserves its own water. The pressure coefficients are authored and the water face depth is capped at 0.65 m. Detached soil, undercuts and overturning waves require a volumetric model.

## Material credits

Brown Mud 02 and Mud Forest supply the two scanned color, normal, roughness and relief sets. Normal XY, roughness and relief share one packed texture per material. The breeze and duckweed maps are generated for this project. Both source scans are CC0. [Brown Mud 02](https://polyhaven.com/a/brown_mud_02) · [Mud Forest](https://polyhaven.com/a/mud_forest) · [Poly Haven license](https://polyhaven.com/license)
