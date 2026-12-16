## Класс для зацикленного плавного переключения нескольких TextureRect 
class_name TextureRectSwitcher extends Control


## Элементы, между которыми происходит переключение
@export var texture_rects: Array[TextureRect] = []

## Продолжительность отображения одного элемента в секундах
@export_range(0.0, 60.0, 0.1, 'or_greater') var display_duration: float = 3.0

## Продолжительность перехода между элементами в секундах
@export_range(0.0, 10.0, 0.1, 'or_greater') var transition_duration: float = 1.0

## Автоматически запускать переключение после готовности узла
@export var autoplay: bool = true

## Переключать элементы в обратном порядке
@export var reverse: bool = false

## Индекс элемента, который будет показан первым
@export_range(0, 100, 1, 'or_greater') var start_index: int = 0

## Использовать плавное сглаживание перехода
@export var smooth_transition: bool = true


## Индекс текущего элемента
var _current_index: int = 0

## Состояние автоматического переключения
var _is_playing: bool = false

## Время, прошедшее с момента последнего переключения
var _elapsed_time: float = 0.0

## Активная анимация перехода
var _transition_tween: Tween


## Настраивает начальное состояние и запускает переключение при необходимости
func _ready() -> void:
	_remove_invalid_rects()

	if texture_rects.is_empty():
		push_warning('TextureRectSwitcher: список TextureRect пуст')
		return

	_current_index = clampi(start_index, 0, texture_rects.size() - 1)
	_update_visibility()

	if autoplay:
		play()


## Обрабатывает таймер автоматического переключения
func _process(delta: float) -> void:
	if not _is_playing or _is_transitioning():
		return

	_elapsed_time += delta

	if _elapsed_time >= display_duration:
		_elapsed_time = 0.0
		next()


## Запускает автоматическое переключение
func play() -> void:
	if texture_rects.size() < 2:
		return

	_is_playing = true
	_elapsed_time = 0.0
	set_process(true)


## Останавливает автоматическое переключение и текущий переход
func stop() -> void:
	_is_playing = false
	_elapsed_time = 0.0
	set_process(false)

	if _is_transitioning():
		_transition_tween.kill()
		_transition_tween = null
		_update_visibility()


## Переключает на следующий элемент с учётом направления
func next() -> void:
	if texture_rects.is_empty():
		return

	_switch_to_index(_get_next_index())


## Переключает на предыдущий элемент с учётом направления
func previous() -> void:
	if texture_rects.is_empty():
		return

	_switch_to_index(_get_previous_index())


## Переключает на элемент с указанным индексом
func show_index(index: int) -> void:
	if texture_rects.is_empty():
		return

	_switch_to_index(posmod(index, texture_rects.size()))


## Возвращает индекс текущего элемента
func get_current_index() -> int:
	return _current_index


## Проверяет, выполняется ли переход
func _is_transitioning() -> bool:
	return _transition_tween != null and _transition_tween.is_running()


## Выполняет переход к указанному элементу
func _switch_to_index(index: int) -> void:
	if texture_rects.is_empty() or index == _current_index:
		return

	if _is_transitioning():
		_transition_tween.kill()
		_transition_tween = null
		_update_visibility()

	var previous_rect: TextureRect = texture_rects[_current_index]
	var next_rect: TextureRect = texture_rects[index]

	if transition_duration <= 0.0:
		previous_rect.visible = false
		previous_rect.modulate.a = 1.0
		next_rect.visible = true
		next_rect.modulate.a = 1.0
		_current_index = index
		_elapsed_time = 0.0
		return

	# Подготавливаем следующий элемент перед запуском анимации
	next_rect.visible = true
	next_rect.modulate.a = 0.0

	_transition_tween = create_tween()
	_transition_tween.set_parallel(true)

	if smooth_transition:
		_transition_tween.set_trans(Tween.TRANS_SINE)
		_transition_tween.set_ease(Tween.EASE_IN_OUT)

	_transition_tween.tween_property(
		previous_rect,
		'modulate:a',
		0.0,
		transition_duration
	)

	_transition_tween.tween_property(
		next_rect,
		'modulate:a',
		1.0,
		transition_duration
	)

	_current_index = index
	_elapsed_time = 0.0

	_transition_tween.finished.connect(_on_transition_finished)


## Завершает переход и скрывает предыдущий элемент
func _on_transition_finished() -> void:
	for i: int in texture_rects.size():
		var texture_rect: TextureRect = texture_rects[i]

		if not is_instance_valid(texture_rect):
			continue

		texture_rect.visible = i == _current_index
		texture_rect.modulate.a = 1.0

	_transition_tween = null


## Возвращает индекс следующего элемента
func _get_next_index() -> int:
	var direction: int = -1 if reverse else 1
	return posmod(_current_index + direction, texture_rects.size())


## Возвращает индекс предыдущего элемента
func _get_previous_index() -> int:
	var direction: int = 1 if reverse else -1
	return posmod(_current_index + direction, texture_rects.size())


## Удаляет пустые ссылки из списка элементов
func _remove_invalid_rects() -> void:
	for i: int in range(texture_rects.size() - 1, -1, -1):
		if not is_instance_valid(texture_rects[i]):
			texture_rects.remove_at(i)


## Обновляет видимость всех элементов в соответствии с текущим индексом
func _update_visibility() -> void:
	for i: int in texture_rects.size():
		var texture_rect: TextureRect = texture_rects[i]

		if not is_instance_valid(texture_rect):
			continue

		texture_rect.visible = i == _current_index
		texture_rect.modulate.a = 1.0
