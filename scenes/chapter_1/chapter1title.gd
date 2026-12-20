## Компонент, отвечающий за рассыпание текста.
@tool
class_name DissolveText extends Control


## Продолжительность эффекта в секундах
@export var duration: float = 2.0

@onready var viewport: SubViewport = $SubViewport ## Область рендеринга
@onready var viewport2: SubViewport = $SubViewport2 ## Область рендеринга
@onready var label: Label = $SubViewport/Control/Label ## Исходный текст
@onready var texture_rect: TextureRect = $SubViewport2/TextureRect ## Отображение текста
@onready var texture_rect2: TextureRect = $TextureRect ## Отображение текста
@onready var dissolve_material: ShaderMaterial = texture_rect.material as ShaderMaterial ## Материал эффекта


## Настраивает отображение текста
func _ready() -> void:
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport2.transparent_bg = true
	viewport2.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	texture_rect.texture = viewport.get_texture()
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_SCALE

	texture_rect2.texture = viewport2.get_texture()
	texture_rect2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect2.stretch_mode = TextureRect.STRETCH_SCALE

	resized.connect(_update_viewport_size)
	_update_viewport_size()
	
	await get_tree().create_timer(7).timeout
	Core.scene_tools.change_scene("res://scenes/chapter_1/chapter1.tscn")


## Обновляет размер области рендеринга
func _update_viewport_size() -> void:
	viewport.size = Vector2i(size.max(Vector2(2, 2)))
	viewport2.size = Vector2i(size.max(Vector2(2, 2)))

	label.position = Vector2.ZERO
	label.size = size

	texture_rect.position = Vector2.ZERO
	texture_rect.size = size
	
	texture_rect2.position = Vector2.ZERO
	texture_rect2.size = size


## Запускает рассыпание текста
func dissolve() -> void:
	if not dissolve_material:
		push_error('На TextureRect отсутствует ShaderMaterial.')
		return

	var tween: Tween = create_tween() ## Анимация распада

	tween.tween_method(set_dissolve_progress, 0.0, 1.0, duration)


## Устанавливает прогресс распада
func set_dissolve_progress(progress: float) -> void:
	dissolve_material.set_shader_parameter('progress', progress)
