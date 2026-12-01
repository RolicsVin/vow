## Класс отображающий текущий FPS игры 
class_name FPSLabel extends Label


## Интервал обновления FPS в секундах
@export_range(0.05, 2.0, 0.05) var update_interval: float = 0.25

## Время до следующего обновления
var _timer: float = 0.0


## Обновляет FPS с заданным интервалом
func _process(delta: float) -> void:
	_timer += delta
	
	if _timer < update_interval:
		return
	
	_timer = 0.0
	text = 'FPS: %d' % Engine.get_frames_per_second()
