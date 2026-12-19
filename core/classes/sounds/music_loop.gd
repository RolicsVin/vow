## Класс для зацикленной музыки
class_name MusicLoop extends Node

signal started
signal ended

enum PlayType {Absolute, Crossfade} ## Тип начала воспроизведения. Crossfade - плавный старт, Absolute - старт сразу с полной громкости

@export var play_type: PlayType = PlayType.Crossfade ## Тип начала воспроизведения
@export var use_start_element: bool = true ## Использовать ли стартовый элемент
@export var looping_start_element: bool = false ## Нужно ли посторять стартовый элемент вместе с лупом

@export var looping: bool = true
@export var loop: AudioStreamPlayer ## Зацикленный, повторяющийся элемент
@export var start: AudioStreamPlayer ## Элемент проигрываемый в начале при переходе на этот луп

@export var time_looping_space: float ## Время задержки между повторениями лупа в секундах

@export var linear_sound: LinearSound ## Служебный класс. Для плавного кросфейда

var is_play: bool = false ## Вот этим управляет сам класс


func _ready() -> void:
	loop.finished.connect(_restart)


func play(): ## Запускает loop
	if use_start_element and start:
		started.emit()
		if play_type == PlayType.Crossfade and linear_sound:
			is_play = true
			linear_sound.linear_on(start)
		else:
			is_play = true
			start.play()
		await start.finished
		if is_play:
			loop.play()
		return
	elif loop:
		started.emit()
		if play_type == PlayType.Crossfade and linear_sound:
			linear_sound.linear_on(loop)
		else:
			loop.play()
		return
	push_warning('У Loop не найдено свойство loop!')


func stop(): ## Останавливает loop
	if play_type == PlayType.Crossfade and linear_sound:
		linear_sound.linear_off(loop)
		is_play = false
		ended.emit()
	else:
		loop.stop()
		is_play = false
		ended.emit()


func _restart():
	if not looping:
		ended.emit()
		return
	
	if not is_play:
		return
	
	if time_looping_space:
		await get_tree().create_timer(time_looping_space).timeout
	
	if not is_play:
		return
	
	if looping_start_element and start:
		start.play()
		await start.finished
	
	if not is_play:
		return
	
	if play_type == PlayType.Crossfade:
		linear_sound.linear_on(loop)
	else:
		loop.play()
