## Управляет качеством шейдеров на основе графических настроек Data
extends Node

## Пути шейдеров, для которых предусмотрена настройка качества
const GAUSSIAN_BLUR_PATH: String = 'res://assets/shaders/gause_smooth.gdshader'
const BLOOM_PATH: String = 'res://assets/shaders/bloom_like_directional_streaks.gdshader'
const SCREEN_POST_PROCESSING_PATH: String = 'res://assets/shaders/screen_post_processing.gdshader'

## Коэффициенты качества от эпического до низкого
const QUALITY_FACTORS: Array[float] = [1.0, 0.75, 0.5, 0.25]

## Состояние исходных и адаптированных материалов текущей сцены
var _material_states: Dictionary = {}

## Текущая активная сцена
var _current_scene: Node

## Последний применённый уровень качества
var _applied_quality: int = -1


## Проверяет смену сцены и графических настроек
func _process(_delta: float) -> void:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return
	
	if scene != _current_scene:
		_current_scene = scene
		_material_states.clear()
		_applied_quality = -1
	
	var quality: int = _get_quality_level()
	if quality != _applied_quality:
		_applied_quality = quality
		_apply_to_node(scene, quality)


## Возвращает допустимый уровень качества из настроек Data
func _get_quality_level() -> int:
	var value: Variant = Data.settings.get('shader_quality', 0)
	if not value is int:
		push_warning('[ShaderQuality] shader_quality должен иметь целочисленное значение')
		return 0
	
	return clampi(value, 0, 4)


## Рекурсивно обрабатывает материалы сцены и отслеживает добавление новых узлов
func _apply_to_node(node: Node, quality: int) -> void:
	if not node.child_entered_tree.is_connected(_on_child_entered_tree):
		node.child_entered_tree.connect(_on_child_entered_tree)
	
	if node is CanvasItem:
		var canvas_item: CanvasItem = node as CanvasItem
		var instance_id: int = canvas_item.get_instance_id()
	
		if _material_states.has(instance_id):
			_apply_saved_state(canvas_item, _material_states[instance_id], quality)
		else:
			var shader_material: ShaderMaterial = canvas_item.material as ShaderMaterial
			if shader_material != null and shader_material.shader != null:
				_cache_and_apply_material(canvas_item, shader_material, quality)
	
	for child: Node in node.get_children():
		_apply_to_node(child, quality)


## Применяет настройки качества к новому узлу после его добавления в сцену
func _on_child_entered_tree(node: Node) -> void:
	_apply_to_node(node, _get_quality_level())


## Сохраняет исходные параметры материала и создаёт его отдельную копию
func _cache_and_apply_material(canvas_item: CanvasItem, shader_material: ShaderMaterial, quality: int) -> void:
	var shader_path: String = shader_material.shader.resource_path
	
	# Градиент прозрачности не участвует в настройке качества
	if shader_path == 'res://assets/shaders/alpha_gradient.gdshader':
		return
	
	# Неизвестные шейдеры не изменяем
	if shader_path != GAUSSIAN_BLUR_PATH \
	and shader_path != BLOOM_PATH \
	and shader_path != SCREEN_POST_PROCESSING_PATH:
		return
	
	var quality_material: ShaderMaterial = shader_material.duplicate(true) as ShaderMaterial
	if quality_material == null:
		return
	
	var state: Dictionary = {
		'quality_material': quality_material,
		'shader_path': shader_path,
		'base_visible': canvas_item.visible,
		'base_parameters': _read_base_parameters(shader_material, shader_path)
	}
	_material_states[canvas_item.get_instance_id()] = state
	_apply_saved_state(canvas_item, state, quality)


## Применяет сохранённое состояние материала с учётом выбранного качества
func _apply_saved_state(canvas_item: CanvasItem, state: Dictionary, quality: int) -> void:
	var shader_path: String = state['shader_path']
	
	# Экранная постобработка не имеет промежуточных уровней качества
	if shader_path == SCREEN_POST_PROCESSING_PATH:
		canvas_item.visible = bool(state['base_visible']) and quality != 4
		return
	
	if quality == 4:
		canvas_item.material = null
		return
		
	# Используем копию материала, чтобы не менять ресурс сцены и другие его экземпляры
	var material: ShaderMaterial = state['quality_material'] as ShaderMaterial
	canvas_item.material = material
	_apply_material_parameters(material, state['base_parameters'], shader_path, quality)


## Сохраняет исходные значения параметров материала из сцены
func _read_base_parameters(shader_material: ShaderMaterial, shader_path: String) -> Dictionary:
	var parameter_names: Array[String] = []
	
	if shader_path == GAUSSIAN_BLUR_PATH:
		parameter_names = ['blur_radius', 'quality']
	elif shader_path == BLOOM_PATH:
		parameter_names = ['samples']
	
	var parameters: Dictionary = {}
	for parameter_name: String in parameter_names:
		var value: Variant = shader_material.get_shader_parameter(parameter_name)
		if value is int or value is float:
			parameters[parameter_name] = value
	
	return parameters


## Масштабирует только параметры, влияющие на вычислительную стоимость эффекта
func _apply_material_parameters(material: ShaderMaterial, base_parameters: Dictionary, shader_path: String, quality: int) -> void:
	var factor: float = QUALITY_FACTORS[quality]
	
	if shader_path == GAUSSIAN_BLUR_PATH:
		if base_parameters.has('blur_radius'):
			var blur_radius: float = float(base_parameters['blur_radius'])
			material.set_shader_parameter('blur_radius', blur_radius * factor)
	
		if base_parameters.has('quality'):
			var blur_quality: int = int(base_parameters['quality'])
			material.set_shader_parameter('quality', maxi(1, roundi(blur_quality * factor)))
	
	elif shader_path == BLOOM_PATH:
		if base_parameters.has('samples'):
			var samples: int = int(base_parameters['samples'])
			material.set_shader_parameter('samples', maxi(5, roundi(samples * factor)))
