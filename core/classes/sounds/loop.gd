## Класс для зацикленной музыки
class_name Loop extends Node

enum PlayType {Absolute, Crossfade} ## Тип начала воспроизведения. Crossfade - плавный старт, Absolute - старт сразу с полной громкости

@export var play_type: PlayType = PlayType.Crossfade ## Тип начала воспроизведения
@export var use_start_element: bool = true ## Использовать ли стартовый элемент

@export var loop: AudioStreamPlayer ## Зацикленный, повторяющийся элемент
@export var start: AudioStreamPlayer ## Элемент проигрываемый в начале при переходе на этот луп

@export var linear_sound: LinearSound ## Служебный класс. Для плавного кросфейда
