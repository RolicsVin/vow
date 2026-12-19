class_name MusicWaveform
extends Control

signal seek_requested(ratio: float)


@export_group("Geometry")
@export_range(16, 512) var bar_count := 120
@export_range(0.0, 20.0) var bar_gap := 3.0
@export_range(0.0, 20.0) var bar_radius := 4.0
@export_range(0.0, 1.0) var min_height := 0.05

@export_group("Colors")
@export var played_color := Color("#29a5ef")
@export var unplayed_color := Color("#454955")

var peaks := PackedFloat32Array()
var progress := 0.0

var played_style := StyleBoxFlat.new()
var unplayed_style := StyleBoxFlat.new()


func _ready() -> void:
	resized.connect(queue_redraw)
	_update_styles()


func _update_styles() -> void:
	played_style.bg_color = played_color
	unplayed_style.bg_color = unplayed_color

	played_style.set_corner_radius_all(int(bar_radius))
	unplayed_style.set_corner_radius_all(int(bar_radius))


func set_peaks(value: PackedFloat32Array) -> void:
	peaks = value
	queue_redraw()


func set_progress(value: float) -> void:
	progress = clampf(value, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	if peaks.is_empty():
		return

	var step := size.x / peaks.size()
	var width := maxf(1.0, step - bar_gap)

	for i in range(peaks.size()):
		var height := maxf(peaks[i], min_height) * size.y

		var rect := Rect2(
			i * step + (step - width) / 2.0,
			(size.y - height) / 2.0,
			width,
			height
		)

		var style := unplayed_style

		if float(i + 1) / peaks.size() <= progress:
			style = played_style

		draw_style_box(style, rect)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and size.x > 0.0:
				var ratio := clampf(
					event.position.x / size.x,
					0.0,
					1.0
				)

				seek_requested.emit(ratio)
