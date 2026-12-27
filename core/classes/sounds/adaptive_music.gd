class_name AdaptiveMusic extends Node

enum TransitionTypes {ABSOLUTE, Crossfade} ## Типы переходов

@export var current_state: int = 0 ## Текущий loop
@export var transition: TransitionTypes ## Используемый тип перехода

@export var loops: Array[MusicLoop] ## Список лупов
@export var linear_sound: LinearSound ## Служебный класс

var is_started: bool = false ## Вот этим управляет сам класс


func start(): ## Запускает музыку
	is_started = true
	current_state = 0
	set_loop(current_state)


func next() -> void: ## Переключает в следующие состояние
	if not is_started:
		return
	current_state = clamp(current_state + 1, 0, len(loops))
	set_loop(current_state)


func set_loop(state: int, transition_type: TransitionTypes = 999) -> void: ## Устанавливает текущий элемент цикла. Можно переопределить тип перехода
	is_started = true
	
	var translate: TransitionTypes
	if transition_type != 999:
		translate = transition_type
	else:
		translate = transition
	
	for loop in loops:
		if loops.find(loop) != state:
			if loop:
				loop.stop()
	
	loops[current_state].play()


func stop(): ## останавливает музыку
	is_started = false
	
	for loop in loops:
		if loop:
			loop.stop()
