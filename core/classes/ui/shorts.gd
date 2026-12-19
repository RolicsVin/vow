@tool
class_name Shorts
extends Control


enum ResizeMode {
	BY_WIDTH,
	BY_HEIGHT
}

enum AspectRatio {
	LANDSCAPE_16_9,
	PORTRAIT_9_16
}


@export var resize_mode: ResizeMode = ResizeMode.BY_WIDTH
@export var aspect_ratio: AspectRatio = AspectRatio.LANDSCAPE_16_9

@export var shorts: bool = false:
	set(value):
		shorts = value

		if is_node_ready():
			if shorts:
				resize_to_aspect_ratio()


func _ready() -> void:
	if shorts:
		resize_to_aspect_ratio()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			shorts = !shorts


func resize_to_aspect_ratio() -> void:
	var ratio: float = 16.0 / 9.0

	match aspect_ratio:
		AspectRatio.LANDSCAPE_16_9:
			ratio = 16.0 / 9.0

		AspectRatio.PORTRAIT_9_16:
			ratio = 9.0 / 16.0

	match resize_mode:
		ResizeMode.BY_WIDTH:
			size = Vector2(size.x, size.x / ratio)

		ResizeMode.BY_HEIGHT:
			size = Vector2(size.y * ratio, size.y)

	# Центрирование по оси X
	var parent := get_parent_control()

	if parent:
		position.x = (parent.size.x - size.x) / 2.0
	else:
		var viewport_size := get_viewport_rect().size
		position.x = (viewport_size.x - size.x) / 2.0
