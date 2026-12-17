extends ScrollContainer

@onready var nodes = [$"../Control/NewGame", $"../Control/Continio", $"../Control/Awards", $"../Control/Exit"]


func _ready() -> void:
	for node in nodes:
		$"../Control/Back".nodes[node] = true


func start():
	$"../Control/Continio".hide()
	$"../ColorRect/AnimationPlayer".play("start")
	$"../Control/Back".show()
	$"../Control/Back/LinearVisible".linear_show()
	$"../Control/Back".modulate = Color.WHITE
	$"../Control/Back/TextureRect2".show()
	$"../Control/Back/TextureRect2".modulate = Color.WHITE
	var material: ShaderMaterial = $"../Control/Back/TextureRect2".material
	material.set_shader_parameter('use_alpha_corrector', false)
	$"../Control/Back/AnimationPlayer".play("state")
	await  $"../ColorRect/AnimationPlayer".animation_finished
	show()


func end():
	$"../ColorRect/AnimationPlayer".play("end")
	await  $"../ColorRect/AnimationPlayer".animation_finished
	hide()


func _on_back_pressed() -> void:
	$"../Control/Back".hide()
	$"../Control/Continio".show()
	$"../Control/Continio/LinearVisible".linear_show()
