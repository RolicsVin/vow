## Управляет настройками игры, графики, окна и звука
extends Control

@export var root: Control

@onready var difficulty_option: OptionButton = $Root/Game/HBoxContainer/OptionButton
@onready var language_option: OptionButton = $Root/Game/Language/OptionButton
@onready var automatic_text_speed: SpinBox = $Root/Game/AutoTextSwith/LineEdit

@onready var vsync_option: OptionButton = $Root/Window/Vsync/Vsync
@onready var noise_slider: HSlider = $Root/Window/Noise/Noise
@onready var brightness_slider: HSlider = $Root/Window/Brigtness/HSlider
@onready var contrast_slider: HSlider = $Root/Window/Contrast/HSlider
@onready var saturation_slider: HSlider = $Root/Window/Saturation/HSlider
@onready var window_mode_option: OptionButton = $Root/Window/WindowMode/OptionButton
@onready var monitor_option: OptionButton = $Root/Window/MonitorNumber/OptionButton

@onready var shader_quality_option: OptionButton = $Root/Graphic/Shader/OptionButton
@onready var particle_quality_option: OptionButton = $Root/Graphic/Particles/OptionButton

@onready var voice_slider: HSlider = $Root/Sound/Characters/HSlider
@onready var sounds_slider: HSlider = $Root/Sound/Sounds/HSlider
@onready var music_slider: HSlider = $Root/Sound/Music/HSlider
@onready var ambient_slider: HSlider = $Root/Sound/Other/HSlider

## Исходная интенсивность шейдеров для восстановления после отключения эффектов
var _shader_intensities: Dictionary = {}


## Инициализирует элементы интерфейса и применяет сохранённые настройки
func _ready() -> void:
	_load_settings_into_controls()
	_connect_controls()
	_apply_all_settings()


## Заполняет элементы интерфейса значениями из Data
func _load_settings_into_controls() -> void:
	var saved_settings: Dictionary = Data.settings

	difficulty_option.select(int(saved_settings.get('difficulty', 1)))
	language_option.select(int(GVisualNovel.get_language()))
	Data.settings['language'] = int(GVisualNovel.get_language())
	automatic_text_speed.value = GVisualNovel.get_automatic_text_switching_speed()
	Data.settings['automatic_text_switching_speed'] = automatic_text_speed.value

	vsync_option.select(0 if saved_settings.get('vsync_enabled', true) else 1)
	window_mode_option.select(int(saved_settings.get('window_mode', 0)))

	# Заполняем список доступных мониторов
	monitor_option.clear()
	for screen_index: int in range(DisplayServer.get_screen_count()):
		monitor_option.add_item('Экран ' + str(screen_index + 1))

	var monitor_index: int = clampi(
		int(saved_settings.get('monitor_index', DisplayServer.window_get_current_screen())),
		0,
		maxi(DisplayServer.get_screen_count() - 1, 0)
	)
	monitor_option.select(monitor_index)

	# Значения ползунков хранятся в Data в формате, который использует экранный шейдер
	noise_slider.value = float(Data.post_processing_parameters.get('noise_intensity', 0.012)) * 100.0
	brightness_slider.value = float(Data.post_processing_parameters.get('brightness', 0.0)) * 100.0
	contrast_slider.value = (
		float(Data.post_processing_parameters.get('contrast', 1.0)) - 1.0
	) * 100.0
	saturation_slider.value = (
		float(Data.post_processing_parameters.get('saturation', 1.0)) - 1.0
	) * 100.0

	shader_quality_option.select(int(saved_settings.get('shader_quality', 1)))
	particle_quality_option.select(int(saved_settings.get('particle_quality', 0)))

	voice_slider.value = float(Data.audio_volumes.get('Voice', 1.0)) * 100.0
	sounds_slider.value = float(Data.audio_volumes.get('SFX', 1.0)) * 100.0
	music_slider.value = float(Data.audio_volumes.get('Music', 1.0)) * 100.0
	ambient_slider.value = float(Data.audio_volumes.get('Ambient', 1.0)) * 100.0


## Подключает сигналы после заполнения полей, чтобы не сохранять промежуточные значения
func _connect_controls() -> void:
	difficulty_option.item_selected.connect(_on_difficulty_selected)
	language_option.item_selected.connect(_on_language_selected)
	automatic_text_speed.value_changed.connect(_on_automatic_text_speed_changed)

	if not vsync_option.item_selected.is_connected(_on_vsync_item_selected):
		vsync_option.item_selected.connect(_on_vsync_item_selected)
	if not noise_slider.value_changed.is_connected(_on_noise_value_changed):
		noise_slider.value_changed.connect(_on_noise_value_changed)
	brightness_slider.value_changed.connect(_on_brightness_value_changed)
	contrast_slider.value_changed.connect(_on_contrast_value_changed)
	saturation_slider.value_changed.connect(_on_saturation_value_changed)
	window_mode_option.item_selected.connect(_on_window_mode_selected)
	monitor_option.item_selected.connect(_on_screen_selected)

	shader_quality_option.item_selected.connect(_on_shader_quality_selected)
	particle_quality_option.item_selected.connect(_on_particle_quality_selected)

	voice_slider.value_changed.connect(_set_audio_volume.bind(StringName('Voice')))
	sounds_slider.value_changed.connect(_set_audio_volume.bind(StringName('SFX')))
	music_slider.value_changed.connect(_set_audio_volume.bind(StringName('Music')))
	ambient_slider.value_changed.connect(_set_audio_volume.bind(StringName('Ambient')))


## Применяет все настройки после инициализации интерфейса
func _apply_all_settings() -> void:
	_apply_vsync(bool(Data.settings.get('vsync_enabled', true)))
	_apply_window_mode(int(Data.settings.get('window_mode', 0)))
	_apply_monitor(int(Data.settings.get('monitor_index', 0)))
	_apply_post_processing()
	_apply_shader_quality(int(Data.settings.get('shader_quality', 1)))
	_apply_particle_quality(int(Data.settings.get('particle_quality', 0)))

	for bus_name: String in Data.audio_volumes:
		Core.audio_server.set_volume(StringName(bus_name), float(Data.audio_volumes[bus_name]))


## Сохраняет выбранный уровень сложности
func _on_difficulty_selected(index: int) -> void:
	Data.settings['difficulty'] = index


## Сохраняет язык и переключает локализацию новеллы
func _on_language_selected(index: int) -> void:
	var language: Replica.Language = (
		Replica.Language.Ru if index == 0 else Replica.Language.En
	)
	Data.settings['language'] = index
	GVisualNovel.set_language(language)


## Обновляет скорость автоматического пролистывания реплик
func _on_automatic_text_speed_changed(value: float) -> void:
	Data.settings['automatic_text_switching_speed'] = value
	GVisualNovel.set_automatic_text_switching_speed(value)


## Сохраняет и применяет режим вертикальной синхронизации
func _on_vsync_item_selected(index: int) -> void:
	var is_enabled: bool = index == 0
	Data.settings['vsync_enabled'] = is_enabled
	_apply_vsync(is_enabled)


## Устанавливает режим вертикальной синхронизации
func _apply_vsync(is_enabled: bool) -> void:
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if is_enabled else DisplayServer.VSYNC_DISABLED
	)


## Обновляет силу шума пост-обработки
func _on_noise_value_changed(value: float) -> void:
	Data.post_processing_parameters['noise_intensity'] = value / 100.0
	_apply_post_processing()


## Обновляет яркость изображения
func _on_brightness_value_changed(value: float) -> void:
	Data.post_processing_parameters['brightness'] = value / 100.0
	_apply_post_processing()


## Обновляет контраст изображения относительно базового значения 1
func _on_contrast_value_changed(value: float) -> void:
	Data.post_processing_parameters['contrast'] = 1.0 + value / 100.0
	_apply_post_processing()


## Обновляет насыщенность изображения относительно базового значения 1
func _on_saturation_value_changed(value: float) -> void:
	Data.post_processing_parameters['saturation'] = 1.0 + value / 100.0
	_apply_post_processing()


## Передаёт параметры Data всем активным узлам пост-обработки
func _apply_post_processing() -> void:
	var post_processing_nodes: Array[Node] = get_tree().root.find_children(
		'PostProcessing',
		'ColorRect',
		true,
		false
	)

	for post_processing_node: Node in post_processing_nodes:
		if post_processing_node.has_method('update_parameters'):
			post_processing_node.call('update_parameters', Data.post_processing_parameters)


## Сохраняет и применяет режим окна
func _on_window_mode_selected(index: int) -> void:
	Data.settings['window_mode'] = index
	_apply_window_mode(index)


## Устанавливает полноэкранный или оконный режим
func _apply_window_mode(index: int) -> void:
	var mode: DisplayServer.WindowMode = (
		DisplayServer.WINDOW_MODE_FULLSCREEN
		if index == 0
		else DisplayServer.WINDOW_MODE_WINDOWED
	)
	DisplayServer.window_set_mode(mode)


## Сохраняет и применяет выбранный монитор
func _on_screen_selected(index: int) -> void:
	Data.settings['monitor_index'] = index
	_apply_monitor(index)


## Переключает окно на указанный монитор с сохранением режима окна
func _apply_monitor(index: int) -> void:
	var was_fullscreen: bool = _is_fullscreen()

	if was_fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

	DisplayServer.window_set_current_screen(index)

	if was_fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


## Проверяет, включён ли полноэкранный режим
func _is_fullscreen() -> bool:
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	return (
		mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)


## Сохраняет и применяет выбранное качество шейдеров
func _on_shader_quality_selected(index: int) -> void:
	Data.settings['shader_quality'] = index
	_apply_shader_quality(index)


## Меняет число выборок шейдера бликов в зависимости от качества
func _apply_shader_quality(index: int) -> void:
	var samples_by_quality: Array[int] = [50, 20, 10, 5]
	var samples: int = samples_by_quality[clampi(index, 0, samples_by_quality.size() - 1)]
	var canvas_items: Array[Node] = get_tree().root.find_children('*', 'CanvasItem', true, false)

	for canvas_item_node: Node in canvas_items:
		var canvas_item: CanvasItem = canvas_item_node as CanvasItem
		var shader_material: ShaderMaterial = canvas_item.material as ShaderMaterial
		if not shader_material or shader_material.get_shader_parameter('samples') == null:
			continue

		var material_id: int = shader_material.get_instance_id()
		if index == 3:
			if not _shader_intensities.has(material_id):
				_shader_intensities[material_id] = shader_material.get_shader_parameter('intensity')
			shader_material.set_shader_parameter('intensity', 0.0)
		elif _shader_intensities.has(material_id):
			shader_material.set_shader_parameter('intensity', _shader_intensities[material_id])
			_shader_intensities.erase(material_id)

		shader_material.set_shader_parameter('samples', samples)


## Сохраняет и применяет количество частиц
func _on_particle_quality_selected(index: int) -> void:
	Data.settings['particle_quality'] = index
	_apply_particle_quality(index)


## Изменяет плотность всех активных систем частиц
func _apply_particle_quality(index: int) -> void:
	var amount_ratios: Array[float] = [1.0, 0.5, 0.0]
	var amount_ratio: float = amount_ratios[clampi(index, 0, amount_ratios.size() - 1)]

	var particle_nodes_2d: Array[Node] = get_tree().root.find_children(
		'*', 'GPUParticles2D', true, false
	)
	for particle_node: Node in particle_nodes_2d:
		(particle_node as GPUParticles2D).amount_ratio = amount_ratio

	var particle_nodes_3d: Array[Node] = get_tree().root.find_children(
		'*', 'GPUParticles3D', true, false
	)
	for particle_node: Node in particle_nodes_3d:
		(particle_node as GPUParticles3D).amount_ratio = amount_ratio


## Сохраняет и применяет громкость выбранной аудиошины
func _set_audio_volume(value: float, bus_name: StringName) -> void:
	var volume: float = clampf(value / 100.0, 0.0, 1.0)
	Data.audio_volumes[String(bus_name)] = volume
	Core.audio_server.set_volume(bus_name, volume)
