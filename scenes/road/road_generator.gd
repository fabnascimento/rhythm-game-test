class_name RoadGenerator
extends Node3D

## Builds a Curve3D from drum hit timestamps and extrudes a road mesh along it.
## Each drum hit creates a turn/bend in the road, making the course musically driven.

@onready var road_path: Path3D = $RoadPath
@onready var car_follower: PathFollow3D = $RoadPath/CarFollower
@onready var road_mesh: MeshInstance3D = $RoadMesh


func build_road(song_data: SongData) -> void:
	var hits := song_data.drum_hits

	if hits.is_empty():
		push_warning("RoadGenerator: No drum hits — using 120 BPM test data")
		hits = _generate_test_hits(30.0)

	# Deduplicate: merge hits closer than MIN_SEGMENT_TIME
	var deduped: Array[float] = []
	var last_hit := -999.0
	for h in hits:
		if h - last_hit >= Constants.MIN_SEGMENT_TIME:
			deduped.append(h)
			last_hit = h

	var curve := _build_curve(deduped)
	road_path.curve = curve
	_generate_road_mesh(curve)
	print("RoadGenerator: Road length = %.1f units" % curve.get_baked_length())


func get_road_curve() -> Curve3D:
	return road_path.curve


func get_total_length() -> float:
	if road_path.curve:
		return road_path.curve.get_baked_length()
	return 0.0


func get_car_follower() -> PathFollow3D:
	return car_follower


# -----------------------------------------------------------------------
# Internal
# -----------------------------------------------------------------------

func _build_curve(hits: Array[float]) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.5  # Sample every 0.5 world units for precision

	var pos := Vector3.ZERO
	var direction := Vector3(0.0, 0.0, -1.0)  # Start traveling -Z (into screen)
	var turn_sign: int = 1
	var prev_time: float = 0.0

	# Start point
	curve.add_point(pos, Vector3.ZERO, direction * 3.0)

	for hit_time in hits:
		var segment_length := (hit_time - prev_time) * Constants.ROAD_SPEED
		segment_length = maxf(segment_length, 2.0)  # Prevent degenerate segments

		# Advance along current direction
		pos += direction * segment_length

		# Rotate to new direction (alternating left / right)
		var turn_angle := deg_to_rad(Constants.TURN_ANGLE_DEG * turn_sign)
		var new_direction := direction.rotated(Vector3.UP, turn_angle)

		# Bezier tangent handles for smooth corners
		var tangent_in  := -direction * (segment_length * Constants.SMOOTHING_FACTOR)
		var tangent_out :=  new_direction * (segment_length * Constants.SMOOTHING_FACTOR)

		curve.add_point(pos, tangent_in, tangent_out)

		direction = new_direction
		turn_sign = -turn_sign
		prev_time = hit_time

	# Final straight runway so the car doesn't fall off the end
	pos += direction * (5.0 * Constants.ROAD_SPEED)
	curve.add_point(pos, -direction * 10.0, Vector3.ZERO)

	return curve


func _generate_road_mesh(curve: Curve3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var total_length := curve.get_baked_length()
	var step_count: int = maxi(int(total_length / 1.5), 4)

	var prev_left  := Vector3.ZERO
	var prev_right := Vector3.ZERO
	var u_prev     := 0.0
	var first      := true

	for i in range(step_count + 1):
		var t    := float(i) / float(step_count)
		var dist := t * total_length

		var xform   := curve.sample_baked_with_rotation(dist, true)
		var center  := xform.origin
		var forward := -xform.basis.z.normalized()

		# Compute road-right vector in the XZ plane
		var right := forward.cross(Vector3.UP).normalized()
		if right.length_squared() < 0.001:
			right = xform.basis.x.normalized()

		var half_w  := Constants.ROAD_WIDTH * 0.5
		var left_pt  := center - right * half_w
		var right_pt := center + right * half_w
		var u: float = dist / maxf(total_length, 1.0) * 10.0  # UV tiling

		if not first:
			# Triangle 1
			st.set_uv(Vector2(0.0, u_prev)); st.add_vertex(prev_left)
			st.set_uv(Vector2(1.0, u_prev)); st.add_vertex(prev_right)
			st.set_uv(Vector2(1.0, u));      st.add_vertex(right_pt)
			# Triangle 2
			st.set_uv(Vector2(0.0, u_prev)); st.add_vertex(prev_left)
			st.set_uv(Vector2(1.0, u));      st.add_vertex(right_pt)
			st.set_uv(Vector2(0.0, u));      st.add_vertex(left_pt)

		prev_left  = left_pt
		prev_right = right_pt
		u_prev     = u
		first      = false

	st.generate_normals()
	var mesh := st.commit()
	road_mesh.mesh = mesh

	# Use scrolling road shader; fall back to a solid material if missing
	var shader := load("res://shaders/road_scroll.gdshader") as Shader
	if shader:
		var shader_mat := ShaderMaterial.new()
		shader_mat.shader = shader
		road_mesh.material_override = shader_mat
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.25, 0.25, 0.28)
		mat.roughness = 0.9
		road_mesh.material_override = mat


func _generate_test_hits(duration: float) -> Array[float]:
	var hits: Array[float] = []
	var t := 0.5
	while t < duration:
		hits.append(t)
		t += 0.5  # 120 BPM = hit every 0.5 seconds
	return hits
