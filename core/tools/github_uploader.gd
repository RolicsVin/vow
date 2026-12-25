## Отправляет файл в репозиторий GitHub 
## через REST API. 
class_name GitHubUploader extends Node

signal upload_finished(success: bool, message: String) ## Результат загрузки

const UPLOAD_ENABLED: bool = false ## Разрешает отправку файлов в GitHub

const API_URL: String = 'https://api.github.com/repos/%s/%s/contents/%s' ## Шаблон адреса API

var owner_repository: String = 'RolicsVin' ## Владелец репозитория
var repo: String = 'data' ## Название репозитория
var token: String = '' ## Токен доступа GitHub
var http: HTTPRequest ## Узел для сетевых запросов

const SECRETS_PATH: String = 'res://secrets.cfg' ## Путь к файлу с секретами


## Загружает токен из secrets.cfg, а если файла нет, возвращает пустую строку
func load_token() -> String:
	var config: ConfigFile = ConfigFile.new()
	if config.load(SECRETS_PATH) != OK:
		push_warning('secrets.cfg не найден, отправка данных отключена')
		return ''
	return str(config.get_value('github', 'token', ''))


## Создаёт узел HTTPRequest и подключает сигнал
func _ready() -> void:
	http = HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(_on_request_completed)


## Создаёт файл в репозитории
func upload_file(path_in_repo: String, text: String) -> void:
	if not UPLOAD_ENABLED:
		return
	
	var url: String = API_URL % [owner_repository, repo, path_in_repo]
	var headers: PackedStringArray = [
		'Authorization: Bearer ' + token,
		'Accept: application/vnd.github+json',
		'User-Agent: GodotGame', # GitHub требует этот заголовок
		'Content-Type: application/json',
	]
	var body: Dictionary = {
		'message': 'Файл создан из Godot',
		'content': Marshalls.utf8_to_base64(text), # GitHub принимает содержимое в base64
	}
	var error: Error = http.request(url, headers, HTTPClient.METHOD_PUT, JSON.stringify(body))
	if error != OK:
		upload_finished.emit(false, 'Не удалось отправить запрос')


## Обрабатывает ответ сервера
func _on_request_completed(
		_result: int,
		code: int,
		_headers: PackedStringArray,
		body: PackedByteArray
) -> void:
	# 201 - файл создан, 200 - файл обновлён
	if code == 201 or code == 200:
		upload_finished.emit(true, 'Файл загружен')
	else:
		upload_finished.emit(false, 'Ошибка %d: %s' % [code, body.get_string_from_utf8()])
