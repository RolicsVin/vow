## Общие данные проекта
extends Node

## Параметры шейдера пост-обработки
var post_processing_parameters: Dictionary = {
	'brightness': 0.0,
	'contrast': 1.0,
	'saturation': 1.0,
	'noise_intensity': 0.01200000057,
	'blur_strength': 0.0
}

## Игровые, графические и оконные настройки
var settings: Dictionary = {
	'difficulty': 1,
	'language': 1,
	'automatic_text_switching_speed': 3.0,
	'vsync_enabled': true,
	'window_mode': 0,
	'monitor_index': 0,
	'shader_quality': 1,
	'particle_quality': 0
}

## Громкость отдельных аудиошин в линейном диапазоне от 0 до 1
var audio_volumes: Dictionary = {
	'Voice': 1.0,
	'SFX': 1.0,
	'Music': 1.0,
	'Ambient': 1.0
}


## Возвращает сохранённые данные синглтона
func get_save() -> Dictionary:
	_print_log()
	print('Собирается сохранение...')

	var save: Dictionary = {
		'post_processing_parameters': post_processing_parameters.duplicate(true),
		'settings': settings.duplicate(true),
		'audio_volumes': audio_volumes.duplicate(true)
	}

	_print_save(save)
	_end_log()
	return save


## Загружает данные синглтона из сохранения
func load_save(save: Dictionary) -> void:
	_print_log()
	print('Загрузка данных...')

	var parameters: Variant = save.get('post_processing_parameters', {})
	if parameters is Dictionary:
		# Обновляем только известные параметры и сохраняем значения по умолчанию
		for parameter_name: String in post_processing_parameters:
			var value: Variant = parameters.get(parameter_name)
			if value is int or value is float:
				post_processing_parameters[parameter_name] = float(value)
			elif parameters.has(parameter_name):
				push_warning(
					'[Data] Параметр «%s» должен иметь числовое значение' % parameter_name
				)
	else:
		push_warning('[Data] post_processing_parameters должен быть Dictionary')

	# Загружаем настройки с проверкой типов и сохраняем значения по умолчанию для новых ключей
	var saved_settings: Variant = save.get('settings', {})
	if saved_settings is Dictionary:
		for setting_name: String in settings:
			if not saved_settings.has(setting_name):
				continue

			var saved_value: Variant = saved_settings[setting_name]
			if typeof(saved_value) == typeof(settings[setting_name]):
				settings[setting_name] = saved_value
			else:
				push_warning('[Data] Некорректный тип настройки «%s»' % setting_name)

	var saved_audio_volumes: Variant = save.get('audio_volumes', {})
	if saved_audio_volumes is Dictionary:
		for bus_name: String in audio_volumes:
			var saved_volume: Variant = saved_audio_volumes.get(bus_name)
			if saved_volume is int or saved_volume is float:
				audio_volumes[bus_name] = clampf(float(saved_volume), 0.0, 1.0)
			elif saved_audio_volumes.has(bus_name):
				push_warning('[Data] Громкость шины «%s» должна быть числом' % bus_name)

	print('Данные загружены:')
	_print_save(save)
	_end_log()


## Выводит заголовок лога синглтона
func _print_log() -> void:
	print('Печатает синглтон Data. (data.gd)--------------------------------------------------------')


## Завершает блок лога синглтона
func _end_log() -> void:
	print('------------------------------------------------------------------------------------------')
	print()


## Выводит словарь через PythonBridge
func _print_save(save: Dictionary) -> void:
	var response: Dictionary = PythonBridge.call_function('stdout', 'pretty_print', [save])
	if response.get('ok', false):
		print(response.get('result', ''))
	else:
		push_error(
			'[Data] Не удалось вывести данные через PythonBridge: %s'
			% response.get('error', 'unknown error')
		)
