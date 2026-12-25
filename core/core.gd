## Ядро игры. 
## Объединяет игровые модули. 
## Защищает игру. 
extends Node

## Ссылки на манифест текущей игры. GitHub имеет приоритет.
const GAME_MANIFEST_GITHUB_URL: String = 'https://api.github.com/repos/The-Iris-Studio/products/contents/vow/vow_manifest.json?ref=main'
const GAME_MANIFEST_GOOGLE_DRIVE_URL: String = ''
const MAX_MANIFEST_SIZE: int = 1024 * 1024 ## Максимальный размер одного JSON-манифеста

const SAVE_PATH: String = 'user://'

const MAX_FPS_SAMPLES: int = 3000 ## Максимальное число хранимых замеров
const FPS_SAMPLE_INTERVAL: float = 5.0 ## Интервал между замерами в секунда

var _buffer: Dictionary = {} ## Общий буффер дял всей игры
## Менеджер аудиосистемы
var audio_server: AudioServerManager = AudioServerManager.new()
var protector: RuntimeProtector ## Защита

var is_collect_info: bool = false ## Собирать ли обезличенную техническую информацию
var time_collect_info: float = 5 ## Как часто собирать информацию (в минутах)

# Инструменты
## Общие инструменты ядра
var tools: GTTools = ToolFactory.make_tool(self, 'res://core/tools/tools.gd', 'Tools')
var window_tools: WindowTools = ToolFactory.make_tool(
	self, 'res://core/tools/window_tools.gd', 'WindowTools'
) ## Инструменты управления окном
var time_tools: TimeTools = ToolFactory.make_tool(
	self, 'res://core/tools/time_tools.gd', 'TimeTools'
) ## Инструменты работы со временем
var scene_tools: SceneTools = ToolFactory.make_tool(
	self, 'res://core/tools/scene_tools.gd', 'SceneTools'
) ## Инструменты управления сценами
var platform_tools: PlatformTools = ToolFactory.make_tool(
	self, 'res://core/tools/platform_tools.gd', 'PlatformTools'
) ## Инструменты определения платформы
var system_tools: GitHubUploader = ToolFactory.make_tool(
	self, 'res://core/tools/github_uploader.gd', 'SystemTools'
) ## Инструменты определения платформы

# Сбор информации
var fps_arr: Array[float] = []
var fps_min: float = INF
var fps_max: float


## Выводит заголовок лога ядра
func _print_log() -> void:
	print('Печатает центральное ядро игры. (core.gd)-------------------------------------------------')


## Завершает блок лога ядра
func _end_log() -> void:
	print('------------------------------------------------------------------------------------------')
	print('')


## Настраивает защиту и запускает проверку кешей релизной сборки
func _ready() -> void:
	_print_log()
	print('Стартовало ядро игры')
	
	print('Создание протектора...')
	protector = RuntimeProtector.new()
	
	# Настраиваем узел до add_child(), поскольку _ready() C++-расширения
	# вызывается непосредственно при добавлении узла в дерево
	protector.debugger_detected.connect(_on_debugger_detected)
	protector.hook_detected.connect(_on_hook_detected)
	protector.tampering_detected.connect(_on_tampering_detected)
	protector.check_interval_ms = 2000
	protector.enable_anti_debug = true
	protector.enable_anti_hook = true
	protector.enable_anti_tamper = false
	protector.reaction_mode = RuntimeProtector.REACTION_CRASH
	
	if OS.has_feature('template'):
		protector.pck_path = _resolve_actual_pck_path()
	
	if not protector.self_test_sha256():
		await push_fatal_error(
			'RuntimeProtector: SHA-256 self-test failed — hash checks cannot be trusted'
		)
		return

	_print_startup_file_hashes()
	
	add_child(protector)
	print('Протектор создан.')
	
	# Запускаем Anti-debug и Anti-hook до загрузки удалённых хешей
	protector.start_protection()
	
	if OS.has_feature('template'):
		await _fetch_expected_hashes()
	else:
		print('Обнаружена работа в редакторе: удалённая проверка отключена')
	
	print('Протектор настроен.')
	_end_log()
	
	# Автоматический сбор и отправка технических данных отключены
	# await get_tree().create_timer(5).timeout
	# collect_fps()
	# await get_tree().create_timer(60 * time_collect_info).timeout
	# if is_collect_info:
	# 	send_data(collect_information())


## Периодически замеряет FPS и обновляет минимум и максимум
func collect_fps() -> void:
	while is_inside_tree(): # Работаем, пока узел находится в дереве
		var current_fps: float = Engine.get_frames_per_second() ## Текущее значение FPS
		fps_arr.append(current_fps)
		if fps_arr.size() > MAX_FPS_SAMPLES: # Не храним больше допустимого числа замеров
			fps_arr.remove_at(0) # Удаляем самый старый замер
		fps_min = minf(fps_min, current_fps)
		fps_max = maxf(fps_max, current_fps)
		await get_tree().create_timer(FPS_SAMPLE_INTERVAL).timeout


## Загружает манифест игры напрямую и включает сверку хешей
func _fetch_expected_hashes() -> void:
	var game_response: Dictionary = {'transport_ok': false}
	var sources: Array[String] = [GAME_MANIFEST_GITHUB_URL, GAME_MANIFEST_GOOGLE_DRIVE_URL]
	for source: String in sources:
		if source.strip_edges().is_empty():
			continue
		var url: String = _resolve_manifest_url(source)
		if url.is_empty():
			continue
		print('[Core] Запрос манифеста: %s' % url)
		game_response = await _download_manifest(url)
		if game_response.get('transport_ok', false):
			break

	if not game_response.get('transport_ok', false):
		push_warning('[Core] Манифест игры недоступен. Удалённая сверка пропущена.')
		_start_protection_without_remote()
		return
	if game_response.get('malformed', false):
		_reject_remote_manifest('[Core] Манифест игры превышает допустимый размер.')
		return

	var game_body: PackedByteArray = game_response.get('body', PackedByteArray())
	var game_manifest: Variant = JSON.parse_string(game_body.get_string_from_utf8())
	if not game_manifest is Dictionary:
		_reject_remote_manifest('[Core] Загруженный манифест игры повреждён или не является JSON-объектом.')
		return

	# Обязательные хеши релизных файлов
	## Ожидаемый хеш PCK
	var pck_hash: Variant = game_manifest.get('pck_cache')
	## Ожидаемый хеш EXE
	var exe_hash: Variant = game_manifest.get('exe_cache')
	## Ожидаемый хеш библиотеки
	var library_hash: Variant = game_manifest.get('lib_cache')
	## Ожидаемый хеш каталога Python
	var runtime_hash: Variant = game_manifest.get('runtime_cache', '')
	
	if not _is_valid_sha256(pck_hash):
		_reject_remote_manifest('[Core] pck_cache отсутствует или содержит некорректный SHA-256.')
		return
	if not _is_valid_sha256(exe_hash):
		_reject_remote_manifest('[Core] exe_cache отсутствует или содержит некорректный SHA-256.')
		return
	if not _is_valid_sha256(library_hash):
		_reject_remote_manifest('[Core] lib_cache отсутствует или содержит некорректный SHA-256.')
		return
	if not runtime_hash is String:
		_reject_remote_manifest('[Core] runtime_cache должен быть строкой.')
		return
	if not runtime_hash.is_empty() and not _is_valid_sha256(runtime_hash):
		_reject_remote_manifest('[Core] runtime_cache содержит некорректный SHA-256.')
		return
	
	# Останавливаем поток на время безопасной настройки новых хешей
	protector.stop_protection()
	
	# Передаём ожидаемые значения в AntiTamper только после полной валидации JSON
	protector.expected_pck_hash = pck_hash
	protector.expected_exe_hash = exe_hash
	protector.expected_library_hash = library_hash
	if not runtime_hash.is_empty():
		protector.runtime_dir_path = OS.get_executable_path().get_base_dir().path_join('python_runtime')
		protector.expected_runtime_dir_hash = runtime_hash
	protector.enable_anti_tamper = true
	
	# Диагностика: ожидаемые хеши из манифеста и фактические хеши файлов
	print('========== СВЕРКА SHA-256 ==========')
	_print_hash_comparison('PCK', protector.pck_path, pck_hash, protector.compute_sha256(protector.pck_path))
	_print_hash_comparison('EXE', OS.get_executable_path(), exe_hash, protector.compute_sha256(OS.get_executable_path()))
	var library_path: String = protector.get_own_module_path()
	_print_hash_comparison('RuntimeProtector', library_path, library_hash, protector.compute_sha256(library_path))
	if not runtime_hash.is_empty():
		var runtime_path: String = OS.get_executable_path().get_base_dir().path_join('python_runtime')
		_print_hash_comparison('Python Runtime', runtime_path, runtime_hash, protector.compute_directory_sha256(runtime_path))
	else:
		print('[Python Runtime] Хеш в манифесте не указан')
	print('===================================')
	
	# Проверяем файлы до запуска фонового потока, чтобы не допустить старта игры
	if not protector.verify_pck_now():
		_reject_remote_manifest('[Core] SHA-256 PCK не совпадает с удалённым манифестом.')
		return
	if not protector.verify_exe_now():
		_reject_remote_manifest('[Core] SHA-256 EXE не совпадает с удалённым манифестом.')
		return
	if not protector.verify_library_now():
		_reject_remote_manifest(
			'[Core] SHA-256 RuntimeProtector DLL не совпадает с удалённым манифестом.'
		)
		return
	if not runtime_hash.is_empty() and not protector.verify_runtime_dir_now():
		_reject_remote_manifest(
			'[Core] SHA-256 каталога python_runtime не совпадает с удалённым манифестом.'
		)
		return
	
	protector.start_protection()


## Выводит ожидаемый и фактический SHA-256 без изменения результата проверки
func _print_hash_comparison(label: String, path: String, expected: String, actual: String) -> void:
	print('[%s]' % label)
	print('Путь: %s' % path)
	print('Манифест: %s' % expected)
	print('Фактически: %s' % (actual if not actual.is_empty() else 'Не удалось вычислить'))
	print('Совпадение: %s' % ('Да' if actual == expected else 'Нет'))


## Загружает один манифест; транспортная ошибка отделена от некорректного содержимого
func _download_manifest(url: String) -> Dictionary:
	## HTTP-клиент для загрузки манифеста
	var http: HTTPRequest = HTTPRequest.new()
	http.timeout = 10.0
	http.body_size_limit = MAX_MANIFEST_SIZE
	add_child(http)
	
	## Код ошибки запуска HTTP-запроса
	## Уникальный параметр для обхода кеша CDN
	var cache_buster: int = Time.get_ticks_usec()
	var separator: String = '&' if url.contains('?') else '?'
	var request_url: String = '%s%sv=%s' % [url, separator, cache_buster]
	
	## Заголовки для обхода кеширования
	var headers: PackedStringArray = [
		'Cache-Control: no-cache, no-store, max-age=0',
		'Pragma: no-cache',
		'Accept: application/vnd.github.raw',
		'User-Agent: VowGame-Godot'
	]
	var request_error: int = http.request(request_url, headers)
	if request_error != OK:
		http.queue_free()
		return {'transport_ok': false}
	
	## Ответ HTTP-клиента
	var response: Array = await http.request_completed
	http.queue_free()
	
	## Результат выполнения HTTP-запроса
	var result: int = response[0]
	## HTTP-код ответа сервера
	var response_code: int = response[1]
	## Загруженное тело ответа
	var body: PackedByteArray = response[3]
	
	if result == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
		return {'transport_ok': true, 'malformed': true}
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return {'transport_ok': false}
	
	return {'transport_ok': true, 'body': body}


## Преобразует ссылки GitHub и Google Drive в прямые URL загрузки
func _resolve_manifest_url(value: Variant) -> String:
	if not value is String or value.strip_edges().is_empty():
		return ''
	var url: String = value.strip_edges()
	if url.begins_with('https://raw.githubusercontent.com/'):
		return url
	# GitHub Contents API returns the raw file when requested with the raw media type.
	# Keep the API URL intact, including its ref query parameter.
	if url.begins_with('https://api.github.com/repos/'):
		return url
	if url.begins_with('https://github.com/'): 
		# https://github.com/owner/repo/blob/branch/path -> raw URL
		var parts: PackedStringArray = url.trim_prefix('https://github.com/').split('/')
		if parts.size() >= 5 and parts[2] == 'blob':
			var path: String = '/'.join(parts.slice(3))
			return 'https://raw.githubusercontent.com/' + parts[0] + '/' + parts[1] + '/' + path
		return ''
	if url.begins_with('https://drive.google.com/'):
		var response: Dictionary = PythonBridge.call_function('tools', 'drive_direct_url', [url])
		if not response.get('ok', false):
			push_warning('[Core] Не удалось разрешить ссылку Google Drive.')
			return ''
		return str(response.get('result', ''))
	return ''


const PCK_PATH_ENV_VAR: String = 'VOW_PCK_PATH' ## Имя переменной окружения, которую ставит launcher.py


func _resolve_actual_pck_path() -> String:
	# Основной источник: переменная окружения от launcher.py. Надёжнее cmdline args,
	# т.к. Godot может вырезать распознанные движком аргументы (в т.ч. --main-pack)
	# из OS.get_cmdline_args() ещё до запуска пользовательского кода.
	var env_path: String = OS.get_environment(PCK_PATH_ENV_VAR)
	if not env_path.is_empty():
		return env_path
	
	# Резерв: пробуем найти --main-pack в cmdline args (вдруг в этой сборке он виден)
	var args: PackedStringArray = OS.get_cmdline_args()
	for i in args.size():
		if args[i] == '--main-pack' and i + 1 < args.size():
			return args[i + 1]
	
	# Последний fallback - старое поведение, если вдруг запущено без лаунчера
	return OS.get_executable_path().get_base_dir().path_join('vow.pck')


## Проверяет формат SHA-256 в нижнем регистре
func _is_valid_sha256(value: Variant) -> bool:
	if not value is String:
		return false
	## Регулярное выражение формата SHA-256
	var regex: RegEx = RegEx.new()
	regex.compile('^[0-9a-f]{64}$')
	return regex.search(value) != null


## Запускает Anti-debug и Anti-hook, если удалённые кеши недоступны
func _start_protection_without_remote() -> void:
	protector.start_protection()


## Блокирует запуск при успешно загруженном, но некорректном манифесте
func _reject_remote_manifest(message: String) -> void:
	push_error(message)
	get_tree().quit(1)


## Обработчик обнаружения отладчика
func _on_debugger_detected(reason: String) -> void:
	print('Debugger detected: ', reason)


## Обработчик обнаружения перехватчика
func _on_hook_detected(reason: String) -> void:
	print('Hook detected: ', reason)


## Обработчик обнаружения изменения файлов
func _on_tampering_detected(reason: String) -> void:
	print('Tampering detected: ', reason)


## Выводит пути и SHA-256 файлов сборки сразу при запуске ядра
func _print_startup_file_hashes() -> void:
	print()
	print('========== ФАЙЛЫ И SHA-256 ==========')

	## Путь к исполняемому файлу
	var executable_path: String = OS.get_executable_path()
	_print_file_hash('EXE', executable_path)

	## Путь к PCK, переданный лаунчером или используемый по умолчанию
	var pck_path: String = _resolve_actual_pck_path()
	_print_file_hash('PCK', pck_path)

	## Путь к библиотеке расширения RuntimeProtector.
	## Берём путь от самого протектора (он находит себя через системный
	## API по адресу своей же функции), а не угадываем его через
	## ConfigFile/globalize_path - так путь всегда верный, независимо от
	## того, куда реально легла dll при экспорте, и от кириллицы в пути.
	var library_path: String = protector.get_own_module_path()
	_print_file_hash('RuntimeProtector', library_path)

	## Путь к каталогу Python Runtime
	var runtime_directory: String = executable_path.get_base_dir().path_join('python_runtime')
	_print_directory_file_hashes(runtime_directory)

	print('====================================')
	print()


## Выводит абсолютный путь и SHA-256 одного файла
func _print_file_hash(file_label: String, file_path: String) -> void:
	print('[%s]' % file_label)
	print('Путь: %s' % file_path)

	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		print('SHA-256: Файл не найден')
		return

	## Вычисленный SHA-256 файла
	var file_hash: String = protector.compute_sha256(file_path)
	if file_hash.is_empty():
		print('SHA-256: Не удалось вычислить хеш')
		return

	print('SHA-256: %s' % file_hash)


## Рекурсивно выводит пути и SHA-256 всех файлов каталога
## Выводит путь и единый SHA-256 всего каталога
func _print_directory_file_hashes(directory_path: String) -> void:
	print('[Python Runtime]')
	print('Каталог: %s' % directory_path)

	if not DirAccess.dir_exists_absolute(directory_path):
		print('Каталог не найден')
		return

	## Вычисляем общий хеш каталога с помощью RuntimeProtector
	var directory_hash: String = protector.compute_directory_sha256(directory_path)
	if directory_hash.is_empty():
		print('SHA-256: Не удалось вычислить хеш каталога')
		return

	print('SHA-256 каталога: %s' % directory_hash)


func save_data() -> String:
	_print_log()
	print('Создание сохранения...')
	
	var save_name = 'vow' + tools.get_project_version() + '_number' + str(len(get_saves())) + '.save'
	
	var icon = window_tools.take_screenshot()
	var screen_size = DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	icon.resize(round(screen_size.x / 3), round(screen_size.y / 3), Image.INTERPOLATE_CUBIC)
	
	var data = {
		'godo_combat': GCombat.get_save(),
		'godo_mini_game': GminiGame.get_save(),
		'godo_visual_novel': GVisualNovel.get_save(),
		'audio_server': audio_server.get_save(),
		'data_singleton': Data.get_save(),
		'scene': get_tree().current_scene.scene_file_path,
		'version': tools.get_project_version(),
		'data': time_tools.get_date(),
		'time': time_tools.get_time(),
		'icon_data': icon.save_jpg_to_buffer()
	}
	
	print('Сохранение создано: ')
	var response: Dictionary = PythonBridge.call_function('stdout', 'pretty_print', [data])
	if response.get("ok", false):
		print(response.get("result", ""))
	else:
		push_error("[Core] Не удалось вывести сохранение через PythonBridge: %s" % response.get("error", "unknown error"))
	print()
	print('Запись сохранения...')
	
	var file = FileAccess.open((SAVE_PATH + save_name).replace('"', ''), FileAccess.WRITE)
	if file == null:
		push_error("[Core] Не удалось создать файл сохранения: %s" % save_name)
		_end_log()
		return ""
	
	file.store_var(data)
	file.close()
	
	print('Сохранение записано.')
	
	_end_log()
	return save_name


func get_saves(): ##Возращает список файлов(Array[String]), если такая папка существует
	var dir = DirAccess.open(SAVE_PATH)
	
	if dir == null:
		_print_log()
		print("Не удалось открыть папку")
		_end_log()
		return
	
	return dir.get_files()


func get_save(save_name: String) -> Dictionary:
	_print_log()
	print('Чтение сохранения...')
	var file = FileAccess.open(SAVE_PATH + save_name, FileAccess.READ)
	if file == null:
		push_error("[Core] Не удалось открыть сохранение для чтения: %s" % save_name)
		_end_log()
		return {}
	
	var raw_data: Variant = file.get_var()
	file.close()
	if not raw_data is Dictionary:
		push_error("[Core] Файл сохранения повреждён или пуст: %s" % save_name)
		_end_log()
		return {}
	
	var data: Dictionary = raw_data
	if not data.has('icon_data'):
		push_error("[Core] В сохранении отсутствуют данные иконки: %s" % save_name)
		_end_log()
		return {}
	
	var icon = Image.new()
	icon.load_jpg_from_buffer(data['icon_data'])
	
	data['icon'] = icon
	data.erase('icon_data')
	
	print('Сохранение прочитано.')
	var response: Dictionary = PythonBridge.call_function('stdout', 'pretty_print', [data])
	print(response.result)
	if not response.get("ok", false):
		push_error("[Core] Не удалось вывести сохранение через PythonBridge: %s" % response.get("error", "unknown error"))
	_end_log()
	
	return data


func load_save(_save: Dictionary) -> void:
	_print_log()
	
	print('Загрузка сохранения...')
	GCombat.load_save(_save['godo_combat'])
	if _save.has('godo_mini_game'):
		GminiGame.load_save(_save['godo_mini_game'])
	GVisualNovel.load_save(_save['godo_visual_novel'])
	if _save.has('audio_server') and _save['audio_server'] is Dictionary:
		audio_server.load_save(_save['audio_server'])
	if _save.has('data_singleton') and _save['data_singleton'] is Dictionary:
		Data.load_save(_save['data_singleton'])
	Core.scene_tools.change_scene(_save['scene'])
	print('Сохранение загружено.')
	
	_end_log()


func _get_obj_on_buffer(k):
	return _buffer[k]


func _get_buffer() -> Dictionary:
	return _buffer


func _write_buffer(obj, k) -> void:
	_buffer[k] = obj


func clear_buffer() -> void:
	push_warning('Буффер был очищен')
	_buffer.clear()


func push_fatal_error(message: String = 'Фатальная ошибка') -> void:
	print(message)
	push_error(message)
	await get_tree().process_frame
	Engine.get_main_loop().quit()


func print_all_singleton_variables() -> void:
	_print_log()
	print('Запрошен лог всех синглтонов')
	push_warning('Запрошен лог всех синглтонов')
	print()
	
	var root := get_tree().root
	
	for singleton in root.get_children():
		var properties := singleton.get_property_list()
		var has_variables := false
		
		for property in properties:
			# Берём только переменные, объявленные в скрипте
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				if not has_variables:
					print("\n========== ", singleton.name, " ==========")
					has_variables = true
				
				var variable_name: String = property.name
				var value = singleton.get(variable_name)
				
				print(variable_name, " = ", value)
	
	_end_log()


func collect_information() -> Dictionary: ## Собирает обезличенную техническую информацию об устройстве
	var graphic = {
		'resolution_width': get_window().size.x,
		'resolution_height': get_window().size.y,
		'fullscreen': int(DisplayServer.window_get_mode(Data.settings['monitor_index'])) == DisplayServer.WindowMode.WINDOW_MODE_FULLSCREEN,
		'vsync': Data.settings['vsync_enabled'],
		'shaders_quality': Data.settings['shader_quality'],
		'particle_quality': Data.settings['particle_quality']
		}
	
	var hardware = {
		'cpu_name': OS.get_processor_name(),
		'gpu_name': RenderingServer.get_video_adapter_name(),
		'ram_mb': OS.get_memory_info()['physical'],
		'vram_mb': null,
		'os_name': OS.get_name(),
		'os_architecture': PythonBridge.call_function('tools.py', 'get_architecture').result,
		'gpu_driver': RenderingServer.get_current_rendering_driver_name(),
		'screen_width': DisplayServer.screen_get_size(Data.settings['monitor_index']).x,
		'screen_height': DisplayServer.screen_get_size(Data.settings['monitor_index']).y,
		}
	
	var perfomance = {
		'fps_average': tools.sum(fps_arr) / max(len(fps_arr), 1),
		'fps_min': fps_min,
		'fps_max': fps_max
	}
	
	var data = {
		'graphic': graphic,
		'hardware': hardware,
		'perfomance': perfomance
		}
	
	return data


func send_data(data: Dictionary) -> void:
	if not system_tools.upload_finished.is_connected(_on_upload_finished):
		system_tools.upload_finished.connect(_on_upload_finished)
	while is_inside_tree():
		# Временная диагностика GitHub: удалить после исправления ошибки.
		print('[GitHub debug] secrets.cfg exists: ', FileAccess.file_exists(GitHubUploader.SECRETS_PATH))
		system_tools.token = system_tools.load_token()
		print('[GitHub debug] token: ', system_tools.token)
		var json_text: String = JSON.stringify(data, '\t')
		system_tools.upload_file(OS.get_name() + str(randi_range(0, 100000000000)) + '_' + str(randi_range(0, 100000000000)) + '.json', json_text)
		
		await get_tree().create_timer(60 * time_collect_info).timeout


func _on_upload_finished(success: bool, message: String) -> void:
	print(success, ' ', message)
