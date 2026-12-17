class_name GTButton extends TextureButton

@export var enabled: bool = true

@export var scene: String

@export var action: String

@export var hidding_on_press: bool = true

@export var animation: AnimationPlayer
@export var blend: float = 0.5

@export var find_animation: bool = true
@export var find_sound: bool = true

@export var sound: AudioStreamPlayer

@export var nodes: Dictionary[Node, bool]

@export var exit_button: bool = false


func _ready() -> void:
	if not enabled:
		return
	
	focus_mode = Control.FOCUS_NONE
	
	if find_animation and not animation:
		for i in get_children():
			if i is AnimationPlayer:
				animation = i
	
	if find_sound and not sound:
		for i in get_children():
			if i is AudioStreamPlayer:
				sound = i
	
	if sound:
		pressed.connect(sound.play)
	
	if hidding_on_press:
		pressed.connect(hide_button)


func show_button() -> void:
	for child in get_children():
		if child is LinearVisible:
			child.linear_show()
	show()


func hide_button() -> void:
	var succes: bool = false
	
	for child in get_children():
		if child is LinearVisible:
			child.linear_hide()
			succes = true
	
	if not succes:
		hide()


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or not enabled:
		return
	
	if action:
		if Input.is_action_just_pressed(action) and enabled:
			await get_tree().create_timer(0.01).timeout
			pressed.emit()
			_pressed()
	
	if is_hovered():
		_play_animation(&"hovered", 0.5)
	else:
		_play_animation(&"state", 0.5)


func _pressed() -> void:
	if not enabled:
		return
	
	for i in nodes:
		if i:
			i.visible = nodes[i]
	
	if not is_visible_in_tree():
		return
	
	if _play_animation(&"pressed", 0.5):
		await animation.animation_finished
	
	if exit_button: # Либо выход из игры либо смена сцены. Два действия не могут быть выполены одновременно
		get_tree().quit()
	elif scene:
		get_tree().change_scene_to_file(scene)


func _play_animation(animation_name: StringName, custom_blend: float = -1.0) -> bool:
	if not enabled:
		return false
	
	if not is_instance_valid(animation):
		return false
	
	if not animation.has_animation(animation_name):
		return false
	
	animation.play(animation_name, custom_blend)
	return true
