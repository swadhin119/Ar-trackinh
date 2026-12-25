class_name CarModel
extends Resource
## A drivable car as CarBuilder made it: metres, +Z forward, wheels on y = 0, centred on x and z.
## Those of the game are made beforehand by tools/bake_cars.gd and lie next to their GLB files.

@export var body: ArrayMesh
## Simple version of everything for the distance, or null.
@export var far: ArrayMesh
@export var size := Vector3.ONE
## One entry per wheel, front axle first. Mesh is null where none was found in the file.
@export var wheel_meshes: Array[ArrayMesh] = []
@export var wheel_positions := PackedVector3Array()
@export var wheel_radii := PackedFloat32Array()
@export var wheel_steers := PackedByteArray()
@export var hull := PackedVector3Array()
## Left headlight and left tail light; the right ones mirror them.
@export var headlight := Vector3.ZERO
@export var taillight := Vector3.ZERO
@export var triangles := 0
@export var found_wheels := false
## How sure it is which end is the front: 0 is a guess.
@export var front_certainty := 0.0


## The ready model of one of the game's cars, or null.
static func ready_made(path: String) -> CarModel:
	var file := path.get_basename() + ".res"
	if not path.begins_with("res://") or not ResourceLoader.exists(file):
		return null
	var model := load(file) as CarModel
	if model and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		for mesh: ArrayMesh in [model.body, model.far] + model.wheel_meshes:
			for surface in mesh.get_surface_count() if mesh else 0:
				mesh.surface_get_material(surface).disable_receive_shadows = true  # see CarBuilder
	return model
