class_name DomeVfx
extends Node3D

## Dome VFX for the Arcane Channeling spell. Visual only — damage pulses are
## server-side (SpellManager._fire_channel_pulse()); this node flashes when the
## server-driven pulse() is called (locally on the host, via RPC on peers).
## No self-timed effects: a per-frame fade here would clobber the flash tween,
## and a self-timer would flash out of phase with the server's pulse schedule.

var _mesh: MeshInstance3D
var _material: StandardMaterial3D
var _flash_tween: Tween = null

func _ready() -> void:
	_build_mesh()

func setup(radius: float) -> void:
	if _mesh:
		_mesh.mesh.radius = radius

## Flash on a server-driven pulse. Restarts cleanly if pulses arrive faster
## than the flash decay (kills any in-flight tween first).
func pulse() -> void:
	if _material == null:
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_material.albedo_color.a = 0.6
	_flash_tween = create_tween()
	_flash_tween.tween_property(_material, "albedo_color:a", 0.25, 0.3)

func _build_mesh() -> void:
	_mesh = MeshInstance3D.new()
	_mesh.name = "DomeMesh"
	var sphere := SphereMesh.new()
	sphere.radius = 4.0
	sphere.height = 4.0
	sphere.radial_segments = 24
	sphere.rings = 12
	_mesh.mesh = sphere

	_material = StandardMaterial3D.new()
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = Color(0.4, 0.2, 0.9, 0.25)
	_material.emission_enabled = true
	_material.emission = Color(0.6, 0.3, 1.0)
	_material.emission_energy_multiplier = 0.8
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh.material_override = _material

	add_child(_mesh)
