extends SceneTree
## Rebuild the Vulkan compute resources after editing the adjacent GLSL sources.
const DIR := "res://addons/mire/shaders/"

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var device := RenderingServer.create_local_rendering_device()
	if not device:
		push_error("Select the Vulkan renderer to compile compute shaders")
		quit(2)
		return
	var failed:=false
	for kernel: String in ["flow","appearance","sky_filter"]:
		var src:=RDShaderSource.new()
		src.source_compute=FileAccess.get_file_as_string(DIR+kernel+".comp")
		var spirv:=device.shader_compile_spirv_from_source(src,false)
		if not spirv.compile_error_compute.is_empty() or spirv.bytecode_compute.is_empty():
			push_error(kernel+" "+spirv.compile_error_compute)
			failed=true
			continue
		var target:=DIR+kernel+".res"
		if ResourceLoader.exists(target):
			var existing:=load(target) as RDShaderFile
			if existing and existing.get_spirv().bytecode_compute==spirv.bytecode_compute:
				print(kernel," matches compiled source")
				continue
		var resource:=RDShaderFile.new()
		resource.set_bytecode(spirv)
		if ResourceSaver.save(resource,target)!=OK:
			push_error("Failed to save "+target)
			failed=true
		else:
			print(kernel," rebuilt from GLSL")
	device.free()
	quit(1 if failed else 0)
