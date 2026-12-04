"""Blender background script, after prepare.py. Export single-mesh, metre-scale GLBs."""
from pathlib import Path
import bpy

root = Path(__file__).resolve().parents[1]
for source, label, budget in (("tree_stump_01", "stump", 7800), ("dead_tree_trunk_02", "alder_log", 6400),
                              ("fern_02", "fern", 2000)):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(root / ".godot" / "scan-sources" / source / "model.gltf"))
    pieces = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    for obj in pieces:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        mesh = obj.data
        mesh.calc_loop_triangles()
        modifier = obj.modifiers.new("Silhouette LOD", "DECIMATE")
        modifier.ratio = min(1, budget / len(mesh.loop_triangles))
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.ops.export_scene.gltf(filepath=str(root / "demo" / "art" / (label+".glb")),
                              export_format="GLB", export_yup=True, export_animations=False,
                              export_image_format="AUTO" if source=="fern_02" else "JPEG", export_jpeg_quality=88)
