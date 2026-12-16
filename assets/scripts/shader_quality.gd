## Управляет качеством шейдера на узле, к которому прикреплён скрипт
class_name ShaderQualityController
extends CanvasItem

## Пути шейдеров, поддерживающих настройку качества
const GAUSSIAN_BLUR_PATH: String = 'res://assets/shaders/gause_smooth.gdshader'
const BLOOM_PATH: String = 'res://assets/shaders/bloom_like_directional_streaks.gdshader'
const SCREEN_POST_PROCESSING_PATH: String = 'res://assets/shaders/screen_post_processing.gdshader'
const RAIN_PATH: String = 'res://assets/vfx/rain/rain.gdshader'
const ALPHA_GRADIENT_PATH: String = 'res://assets/shaders/alpha_gradient.gdshader'

## Коэффициенты качества от эпического до низкого
const QUALITY_FACTORS: Array[float] = [1.0, 0.75, 0.5, 0.25]

## Исходный материал узла
var _base_material: ShaderMaterial

## Копия материала, параметры которой изменяются скриптом
var _quality_material: ShaderMaterial

## Исходные значения параметров шейдера
var _base_parameters: Dictionary = {}

## Исходная видимость узла
var _base_visible: bool = true

## Путь активного шейдера
var _shader_path: String = ''

## Последний применённый уровень качества
var _applied_quality: int = -1


## Сохраняет исходный материал и применяет текущий уровень качества
func _ready() -> void:
	_base_material = material as ShaderMaterial
	if _base_material == null or _base_material.shader == null:
		set_process(false)
		return

	_shader_path = _base_material.shader.resource_path
	if _shader_path == ALPHA_GRADIENT_PATH:
		set_process(false)
		return

	if _shader_path != GAUSSIAN_BLUR_PATH \
	and _shader_path != BLOOM_PATH \
	and _shader_path != SCREEN_POST_PROCESSING_PATH \\
	and _shader_path != RAIN_PATH:
		set_process(false)
		return

	_base_visible = visible
	_quality_material = _base_material.duplicate(true) as ShaderMaterial
	if _quality_material == null:
		set_process(false)
		return

	_base_parameters = _read_base_parameters()
	_apply_quality(_get_quality_level())


## Проверяет изменение уровня качества в настройках
func _process(_delta: float) -> void:
	var quality: int = _get_quality_level()
	if quality != _applied_quality:
		_apply_quality(quality)


## Возвращает допустимый уровень качества из настроек Data
func _get_quality_level() -> int:
	var value: Variant = Data.settings.get('shader_quality', 0)
	if typeof(value) != TYPE_INT:
		push_warning('[ShaderQualityController] shader_quality должен быть целым числом')
		return 0

	return clampi(value, 0, 4)


## Считывает исходные параметры, включая значения по умолчанию из шейдера
func _read_base_parameters() -> Dictionary:
	var parameter_names: Array[String] = []

	if _shader_path == GAUSSIAN_BLUR_PATH:
		parameter_names = ['blur_radius', 'quality']
	elif _shader_path == BLOOM_PATH:
		parameter_names = ['samples']
	elif _shader_path == RAIN_PATH:
		parameter_names = ['layers']

	var parameters: Dictionary = {}
	for parameter_name: String in parameter_names:
		var value: Variant = _base_material.get_shader_parameter(parameter_name)
		if value == null:
			value = _get_shader_default(parameter_name)

		if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
			parameters[parameter_name] = value

	return parameters


## Возвращает значение uniform по умолчанию, объявленное в шейдере
func _get_shader_default(parameter_name: String) -> Variant:
	for uniform: Dictionary in _base_material.shader.get_shader_uniform_list():
		if uniform.get('name') == parameter_name:
			return uniform.get('default_value')

	return null


## Применяет выбранный уровень качества к материалу узла
func _apply_quality(quality: int) -> void:
	_applied_quality = quality

	# Постобработка экрана управляется только видимостью узла
	if _shader_path == SCREEN_POST_PROCESSING_PATH:
		visible = _base_visible and quality != 4
		return

	# При отключении эффекта временно снимаем материал, сохраняя его для восстановления
	if quality == 4:
		material = null
		return

	material = _quality_material
	_apply_material_parameters(quality)


## Масштабирует вычислительно затратные параметры относительно исходных значений
func _apply_material_parameters(quality: int) -> void:
	var factor: float = QUALITY_FACTORS[quality]

	if _shader_path == GAUSSIAN_BLUR_PATH:
		if _base_parameters.has('blur_radius'):
			var blur_radius: float = float(_base_parameters['blur_radius'])
			_quality_material.set_shader_parameter('blur_radius', blur_radius * factor)

		if _base_parameters.has('quality'):
			var blur_quality: int = int(_base_parameters['quality'])
			_quality_material.set_shader_parameter(
				'quality',
				maxi(1, roundi(blur_quality * factor))
			)

	elif _shader_path == BLOOM_PATH and _base_parameters.has('samples'):
		var samples: int = int(_base_parameters['samples'])
		_quality_material.set_shader_parameter('samples', maxi(5, roundi(samples * factor)))

	elif _shader_path == RAIN_PATH and _base_parameters.has('layers'):
		var layers: int = int(_base_parameters['layers'])
		_quality_material.set_shader_parameter('layers', clampi(roundi(layers * factor), 1, 8))
