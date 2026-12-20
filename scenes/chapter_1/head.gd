## Скрипт, отвечающий за рассыпание текста.
extends Label


## Продолжительность эффекта в секундах
@export var duration: float = 2.0

## Материал с шейдером распада
@onready var dissolve_material: ShaderMaterial = material as ShaderMaterial


func _ready() -> void:
	$"..".size = DisplayServer.screen_get_size()
	dissolve()


## Запускает эффект рассыпания текста
func dissolve(duration: float = 2.0) -> void:
	var shader_material: ShaderMaterial = $"../../TextureRect".material as ShaderMaterial
	var tween: Tween = create_tween()

	tween.tween_method(
		func(value: float) -> void:
			shader_material.set_shader_parameter('progress', value),
		0.0,
		1.0,
		duration
	)


## Устанавливает прогресс распада
func set_dissolve_progress(progress: float) -> void:
	dissolve_material.set_shader_parameter('progress', progress)
