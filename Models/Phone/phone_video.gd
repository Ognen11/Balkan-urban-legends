extends Control
## A video message on the flip phone, from a file or live from a camera: the picture, a thin player bar, and the static it can break up into.

const PICTURE := """
shader_type canvas_item;
varying vec4 tint;
uniform float tear = 0.0;
uniform float clock = 0.0;
float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
void vertex() { tint = COLOR; }
void fragment() {
	vec2 at = UV;
	float band = floor(at.y * 26.0);
	float jump = step(1.0 - tear * 0.55, hash(band + floor(clock * 24.0) * 7.0));
	at.x += jump * (hash(band * 3.0 + floor(clock * 24.0)) - 0.5) * 0.5 * tear;
	vec3 seen = texture(TEXTURE, clamp(at, 0.0, 1.0)).rgb;
	seen.r = mix(seen.r, texture(TEXTURE, clamp(at + vec2(0.03 * tear, 0.0), 0.0, 1.0)).r, 0.8);
	COLOR = vec4(seen * tint.rgb, 1.0);
}
"""
const SNOW := """
shader_type canvas_item;
uniform float amount = 0.0;
uniform float clock = 0.0;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
void fragment() {
	float tick = floor(clock * 30.0);
	vec2 cell = floor(UV * vec2(150.0, 200.0));
	float grain = hash(cell + vec2(mod(tick * 17.0, 211.0), mod(tick * 31.0, 197.0)));
	float roll = fract(UV.y * 1.4 - clock * 0.9);
	float level = grain * (0.55 + 0.45 * smoothstep(0.0, 0.25, roll) * smoothstep(1.0, 0.7, roll));
	level *= 0.8 + 0.2 * sin(UV.y * 600.0);
	float cover = step(1.0 - amount, hash(vec2(floor(UV.y * 48.0), mod(tick, 97.0)) + 3.1));
	COLOR = vec4(vec3(level * 0.86, level * 0.93, level * 0.96), max(cover, step(0.999, amount)));
}
"""

## 0 is a clean picture, 1 is nothing but static.
var noise := 0.0:
	set(value):
		noise = value
		_picture.material.set_shader_parameter("tear", value)
		_snow.material.set_shader_parameter("amount", value)
		_snow.visible = value > 0.0
var _picture := VideoStreamPlayer.new()
var _live := TextureRect.new()
var _snow := ColorRect.new()
var _bar := Control.new()
var _clock := 0.0
var _length := 0.0
var _live_time := -1.0
## It says LIVE instead of how far it has played.
var _on_air := false


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	_picture.expand = true
	# The backlight is brighter than white, and would burn her face away.
	_picture.self_modulate = Color(0.68, 0.68, 0.68)
	_picture.material = _material(PICTURE)
	_live.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_live.self_modulate = Color(0.9, 0.9, 0.9)
	_live.material = _picture.material
	_live.hide()
	_snow.material = _material(SNOW)
	_snow.visible = false
	for part: Control in [_picture, _live, _snow, _bar]:
		part.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(part)
		part.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_bar.draw.connect(_draw_bar)


func _material(code: String) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = Shader.new()
	made.shader.code = code
	return made


## `length` is in seconds: a Theora stream does not know its own.
func play(video: VideoStream, length: float, bus: StringName, volume: float) -> void:
	_length = length
	_picture.stream = video
	_picture.bus = bus
	_picture.volume_db = volume
	_picture.play()


## Shows the pictures of a camera in the level instead of a file. Whoever films it calls seek_live().
func show_live(pictures: Texture2D, length: float, on_air: bool) -> void:
	_length = length
	_on_air = on_air
	_live.texture = pictures
	_live.show()
	_picture.hide()
	seek_live(0.0)


func seek_live(time: float) -> void:
	_live_time = time


func stop() -> void:
	_picture.stop()


func position_in_video() -> float:
	return _live_time if _live_time >= 0.0 else _picture.stream_position


func is_playing() -> bool:
	return _picture.is_playing()


func _process(delta: float) -> void:
	_clock += delta
	_picture.material.set_shader_parameter("clock", _clock)
	_snow.material.set_shader_parameter("clock", _clock)
	_bar.queue_redraw()


func _draw_bar() -> void:
	if noise >= 1.0:
		return
	var font := ThemeDB.fallback_font
	var at := clampf(position_in_video(), 0.0, _length)
	_bar.draw_rect(Rect2(0, size.y - 34, size.x, 34), Color(0.0, 0.0, 0.0, 0.42))
	if _on_air:
		if fmod(_clock, 1.0) < 0.6:
			_bar.draw_circle(Vector2(22, size.y - 17), 7.0, Color("#ef3b2d"))
		_bar.draw_string(font, Vector2(38, size.y - 10), "LIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color.WHITE)
		return
	_bar.draw_colored_polygon(PackedVector2Array([Vector2(14, size.y - 25), Vector2(28, size.y - 17), Vector2(14, size.y - 9)]), Color.WHITE)
	var track := Rect2(42, size.y - 19, size.x - 150, 4)
	_bar.draw_rect(track, Color(1, 1, 1, 0.3))
	_bar.draw_rect(Rect2(track.position, Vector2(track.size.x * at / maxf(_length, 0.1), 4)), Color.WHITE)
	_bar.draw_string(font, Vector2(size.x - 96, size.y - 11), "0:%02d / 0:%02d" % [int(at), roundi(_length)], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
