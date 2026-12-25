extends Control


func _ready() -> void:
	$Control4/LinearVisible.linear_show()


## Обновляет параметр постобработки и сохраняет его в Data
func _update_post_processing_parameter(parameter_name: String, value: float) -> void:
	Data.post_processing_parameters[parameter_name] = value / 100.0
	$PortProcessing.update_parameters(Data.post_processing_parameters)


## Изменяет яркость изображения
func _on_h_slider_value_changed(value: float) -> void:
	_update_post_processing_parameter('brightness', value)


## Изменяет интенсивность шума
func _on_h_slider_noise_value_changed(value: float) -> void:
	_update_post_processing_parameter('noise_intensity', value)


## Изменяет насыщенность изображения
func _on_nasy_value_changed(value: float) -> void:
	_update_post_processing_parameter('saturation', value)


## Изменяет контраст изображения
func _on_contrast_value_changed(value: float) -> void:
	_update_post_processing_parameter('contrast', value)


func _on_ru_pressed() -> void:
	$Control4/LinearVisible.linear_hide()
	$Control4/En.hide()
	$Control4/Ru.hide()
	GVisualNovel.set_language(Replica.Language.Ru)
	await get_tree().create_timer(1).timeout
	$Control/LinearVisible.linear_show()


func _on_en_pressed() -> void:
	$Control4/LinearVisible.linear_hide()
	$Control4/En.hide()
	$Control4/Ru.hide()
	GVisualNovel.set_language(Replica.Language.En)
	await get_tree().create_timer(1).timeout
	$Control/LinearVisible.linear_show()


func _on_brigtness_pressed() -> void:
	$Control/LinearVisible.linear_hide()
	await get_tree().create_timer(1).timeout
	$Control2/LinearVisible.linear_show()


func _on_gt_button_pressed() -> void:
	$Control2/LinearVisible.linear_hide()
	await get_tree().create_timer(1).timeout
	$Control3/LinearVisible.linear_show()


func _on_settings_pressed() -> void:
	# Новая игра не должна восстанавливать диалог предыдущего прохождения.
	var buffer: Dictionary = GVisualNovel._get_buffer()
	buffer.erase('chat')
	buffer['history'] = []
	$Control3/LinearVisible.linear_hide()
	await get_tree().create_timer(1).timeout
	Core.scene_tools.change_scene('res://scenes/chapter_1/chapter1.tscn')


func _process(_delta: float) -> void:
	if Core.platform_tools.is_mobile():
		if $Control5.visible:
			if not $Control5/LineEdit.has_focus():
				$Control5/LineEdit.grab_focus()
