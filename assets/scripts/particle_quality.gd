## Управляет качеством 2D-частиц на узле, к которому прикреплён скрипт
class_name ParticleQualityController
extends Node2D

## Коэффициенты количества частиц для полного и среднего качества
const QUALITY_FACTORS: Array[float] = [1.0, 0.5]

## Исходное количество частиц
var _base_amount: int = 1

## Исходное состояние эмиссии
var _base_emitting: bool = true

## Исходная видимость узла
var _base_visible: bool = true

## Последний применённый уровень качества
var _applied_quality: int = -1


## Сохраняет исходные параметры частиц и применяет текущий уровень качества
func _ready() -> void:
	if get_class() not in ['GPUParticles2D', 'CPUParticles2D']:
		push_warning('[ParticleQualityController] Скрипт предназначен только для GPUParticles2D и CPUParticles2D')
		set_process(false)
		return

	_base_amount = int(get('amount'))
	_base_emitting = bool(get('emitting'))
	_base_visible = visible

	_apply_quality(_get_quality_level())


## Проверяет изменение уровня качества в настройках
func _process(_delta: float) -> void:
	var quality: int = _get_quality_level()
	if quality != _applied_quality:
		_apply_quality(quality)


## Возвращает допустимый уровень качества из настроек Data
func _get_quality_level() -> int:
	var value: Variant = Data.settings.get('particle_quality', 0)
	if typeof(value) != TYPE_INT:
		push_warning('[ParticleQualityController] particle_quality должен быть целым числом')
		return 0

	return clampi(value, 0, 2)


## Применяет выбранный уровень качества к количеству и состоянию частиц
func _apply_quality(quality: int) -> void:
	_applied_quality = quality

	# При отключении скрываем эффект и останавливаем создание новых частиц
	if quality == 2:
		set('emitting', false)
		visible = false
		return

	# Восстанавливаем исходное состояние узла и масштабируем количество частиц
	visible = _base_visible
	set('amount', maxi(1, roundi(_base_amount * QUALITY_FACTORS[quality])))
	set('emitting', _base_emitting)
