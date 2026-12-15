@tool
## Панель «Записки» для правой док-области редактора (рядом с «Инспектором» и «Узлом»). 
## Хранит общие записки проекта, не привязанные к сцене, и сохраняет их в JSON-файл. 
class_name IrisMemosDock extends VBoxContainer

## Файл с сохранёнными записками
const MEMOS_PATH: String = 'res://addons/iris_notes/memos.json'
const SAVE_DELAY: float = 0.6 ## Пауза после последней правки перед сохранением, сек
const MIN_MEMO_HEIGHT: float = 80.0 ## Минимальная высота поля записки

var plugin: PathNotesPlugin ## Ссылка на основной плагин (нужна для текстов интерфейса)
var memos: Array[Dictionary] = [] ## Записки в порядке отображения: словари с ключом text
var is_dirty: bool = false ## Есть ли правки, ещё не записанные в файл
var cards_container: VBoxContainer ## Контейнер карточек (только карточки, порядок = memos)
var empty_label: Label ## Подсказка, видимая пока записок нет
var save_timer: Timer ## Таймер отложенного сохранения
var delete_dialog: ConfirmationDialog ## Диалог подтверждения удаления
var pending_delete_card: Control = null ## Карточка, ожидающая подтверждения удаления


func _ready() -> void: ## Строит интерфейс панели и загружает записки
	# Кнопка добавления новой записки
	var add_button: Button = Button.new()
	add_button.text = plugin._ui_text('memo_add')
	add_button.icon = EditorInterface.get_editor_theme().get_icon('Add', 'EditorIcons')
	add_button.pressed.connect(_on_add_pressed)
	add_child(add_button)

	# Прокручиваемая область без горизонтальной прокрутки
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var content_container: VBoxContainer = VBoxContainer.new()
	content_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content_container)

	# Подсказка для пустого списка. Лежит внутри прокрутки не случайно: пока вкладка скрыта,
	# у Label с автопереносом нулевая ширина и огромная минимальная высота. Вне прокрутки
	# она растягивала бы весь правый док и выталкивала нижнюю панель за пределы окна
	empty_label = Label.new()
	empty_label.text = plugin._ui_text('memo_empty')
	empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_label.modulate = Color(1, 1, 1, 0.6)
	content_container.add_child(empty_label)

	# Список карточек записок
	cards_container = VBoxContainer.new()
	cards_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_container.add_child(cards_container)

	# Таймер, чтобы не писать файл на каждое нажатие клавиши
	save_timer = Timer.new()
	save_timer.one_shot = true
	save_timer.wait_time = SAVE_DELAY
	save_timer.timeout.connect(flush)
	add_child(save_timer)

	# Диалог подтверждения удаления
	delete_dialog = ConfirmationDialog.new()
	delete_dialog.title = plugin._ui_text('memo_delete')
	delete_dialog.dialog_text = plugin._ui_text('memo_delete_confirm')
	delete_dialog.confirmed.connect(_on_delete_confirmed)
	add_child(delete_dialog)

	_load_memos()
	for memo: Dictionary in memos:
		_add_card(memo['text'], -1)
	_update_empty_label()


func _exit_tree() -> void: ## Не теряем несохранённые правки при закрытии панели
	flush()


## Немедленно сохраняет записки, если есть несохранённые правки
func flush() -> void:
	if not is_dirty:
		return
	save_timer.stop()
	_save_memos()


## Создаёт карточку записки на позиции index (-1 = в конец) и возвращает её поле ввода
func _add_card(text: String, index: int) -> TextEdit:
	var card: PanelContainer = PanelContainer.new()
	var row: HBoxContainer = HBoxContainer.new()
	card.add_child(row)

	# Поле ввода растёт по высоте вместе с текстом
	var text_edit: TextEdit = TextEdit.new()
	text_edit.text = text
	text_edit.placeholder_text = plugin._ui_text('memo_placeholder')
	text_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	text_edit.scroll_fit_content_height = true
	text_edit.custom_minimum_size = Vector2(0, MIN_MEMO_HEIGHT)
	text_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_edit)

	var delete_button: Button = Button.new()
	delete_button.icon = EditorInterface.get_editor_theme().get_icon('Remove', 'EditorIcons')
	delete_button.flat = true
	delete_button.tooltip_text = plugin._ui_text('memo_delete')
	delete_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	delete_button.pressed.connect(_on_delete_pressed.bind(card, text_edit))
	row.add_child(delete_button)

	# Сигналы подключаем после установки текста, чтобы не вызвать лишнее сохранение
	text_edit.text_changed.connect(_on_text_changed.bind(card, text_edit))
	text_edit.focus_exited.connect(flush)

	cards_container.add_child(card)
	cards_container.move_child(card, index)
	return text_edit


## Показывает подсказку только когда записок нет
func _update_empty_label() -> void:
	empty_label.visible = memos.is_empty()


## Помечает данные изменёнными и перезапускает таймер сохранения
func _schedule_save() -> void:
	is_dirty = true
	save_timer.start()


## Удаляет записку вместе с карточкой
func _delete_card(card: Control) -> void:
	memos.remove_at(card.get_index()) # Порядок карточек совпадает с порядком memos
	cards_container.remove_child(card)
	card.queue_free()
	_update_empty_label()
	_schedule_save()


## Загружает записки из JSON-файла
func _load_memos() -> void:
	memos.clear()
	if not FileAccess.file_exists(MEMOS_PATH):
		return

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MEMOS_PATH))
	if not (parsed is Dictionary and parsed.get('memos') is Array):
		push_warning('Iris Notes: не удалось прочитать ' + MEMOS_PATH)
		return

	for item: Variant in parsed['memos']:
		if item is Dictionary:
			memos.append({'text': String(item.get('text', ''))})


## Сохраняет записки в JSON-файл
func _save_memos() -> void:
	var file: FileAccess = FileAccess.open(MEMOS_PATH, FileAccess.WRITE)
	if file == null:
		push_error('Iris Notes: не удалось записать ' + MEMOS_PATH)
		return
	file.store_string(JSON.stringify({'memos': memos}, '\t'))
	is_dirty = false


## Добавляет новую пустую записку в начало списка и ставит в неё курсор
func _on_add_pressed() -> void:
	memos.push_front({'text': ''})
	var text_edit: TextEdit = _add_card('', 0)
	text_edit.grab_focus()
	_update_empty_label()
	_schedule_save()


## Переносит набранный текст в данные
func _on_text_changed(card: Control, text_edit: TextEdit) -> void:
	memos[card.get_index()]['text'] = text_edit.text
	_schedule_save()


## Удаляет пустую записку сразу, а непустую — после подтверждения
func _on_delete_pressed(card: Control, text_edit: TextEdit) -> void:
	if text_edit.text.strip_edges().is_empty():
		_delete_card(card)
		return
	pending_delete_card = card
	delete_dialog.popup_centered()


## Удаляет записку, удаление которой подтвердили в диалоге
func _on_delete_confirmed() -> void:
	if is_instance_valid(pending_delete_card):
		_delete_card(pending_delete_card)
	pending_delete_card = null
