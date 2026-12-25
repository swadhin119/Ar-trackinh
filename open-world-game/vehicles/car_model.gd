class_name CarModel
extends RefCounted
## A drivable car as CarBuilder made it: metres, +Z forward, wheels on y = 0, centred on x and z.

var body: ArrayMesh
var size := Vector3.ONE
## One entry per wheel, front axle first. Mesh is null where none was found in the file.
var wheel_meshes: Array[ArrayMesh] = []
var wheel_positions := PackedVector3Array()
var wheel_radii := PackedFloat32Array()
var wheel_steers := PackedByteArray()
var hull := PackedVector3Array()
## Left headlight and left tail light; the right ones mirror them.
var headlight := Vector3.ZERO
var taillight := Vector3.ZERO
var triangles := 0
var found_wheels := false
## How sure it is which end is the front: 0 is a guess.
var front_certainty := 0.0
