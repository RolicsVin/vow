@tool
## Плагин для прикрепления текстовых подсказок к файлам и папкам в панели «Файловая система» 
## и к узлам в панели «Сцена». Файлы определяются по uid, путь служит запасным вариантом. 
## Подсказки узлов хранятся в их свойстве editor_description, которое сам редактор 
## показывает тултипом в дереве сцены. 
class_name PathNotesPlugin extends EditorPlugin

const NOTES_PATH: String = 'res://addons/iris_notes/iris_notes.json' ## Файл с сохранёнными подсказками
const NOTE_MARKER: String = '📝 ' ## Префикс, по которому узнаём наши тултипы

## Тексты интерфейса. Для неизвестных языков используется английский.
const UI_TEXT: Dictionary = {
	'en': {
		'dialog_title': 'Note',
		'edit_note': 'Edit Note...',
		'undo_edit_note': 'Edit Node Note',
		'memos_tab': 'Memos',
		'memo_add': 'New Memo',
		'memo_placeholder': 'Write a memo…',
		'memo_empty': 'No memos yet.\nPress “New Memo” to write the first one.',
		'memo_delete': 'Delete Memo',
		'memo_delete_confirm': 'Delete this memo? This cannot be undone.',
	},
	'ru': {
		'dialog_title': 'Подсказка',
		'edit_note': 'Изменить подсказку…',
		'undo_edit_note': 'Изменить подсказку узла',
		'memos_tab': 'Записки',
		'memo_add': 'Новая записка',
		'memo_placeholder': 'Напишите записку…',
		'memo_empty': 'Записок пока нет.\nНажмите «Новая записка», чтобы написать первую.',
		'memo_delete': 'Удалить записку',
		'memo_delete_confirm': 'Удалить эту записку? Это действие нельзя отменить.',
	},
}

var entries: Array[Dictionary] = [] ## Все подсказки: словари с ключами uid, path и text
var by_uid: Dictionary = {} ## Индекс «uid -> запись»
var by_path: Dictionary = {} ## Индекс «путь -> запись»
var context_menu: ContextMenu ## Плагин контекстного меню
var scene_context_menu: SceneContextMenu ## Плагин контекстного меню дерева сцены
var tooltip_plugin: NoteTooltip ## Плагин, дополняющий тултипы файлов заметкой
var edit_dialog: ConfirmationDialog ## Диалог редактирования подсказки
var note_input: TextEdit ## Поле ввода текста подсказки
var edited_path: String = '' ## Путь, подсказка которого сейчас редактируется
var edited_node: Node = null ## Узел сцены, подсказка которого сейчас редактируется
var memos_dock: IrisMemosDock ## Панель «Записки» в правой док-области


func _enter_tree() -> void: ## Включение плагина
	_load_notes()
	_sync_entries()

	# Создаём диалог редактирования
	edit_dialog = ConfirmationDialog.new()
	edit_dialog.title = _ui_text('dialog_title')
	note_input = TextEdit.new()
	note_input.custom_minimum_size = Vector2(400, 120)
	edit_dialog.add_child(note_input)
	edit_dialog.confirmed.connect(_on_dialog_confirmed)
	EditorInterface.get_base_control().add_child(edit_dialog)

	# Регистрируем пункт контекстного меню
	context_menu = ContextMenu.new()
	context_menu.plugin = self
	add_context_menu_plugin(EditorContextMenuPlugin.CONTEXT_SLOT_FILESYSTEM, context_menu)

	# Регистрируем пункт контекстного меню дерева сцены
	scene_context_menu = SceneContextMenu.new()
	scene_context_menu.plugin = self
	add_context_menu_plugin(EditorContextMenuPlugin.CONTEXT_SLOT_SCENE_TREE, scene_context_menu)

	# Регистрируем плагин тултипов для файлов
	tooltip_plugin = NoteTooltip.new()
	tooltip_plugin.plugin = self
	var dock: FileSystemDock = EditorInterface.get_file_system_dock()
	dock.add_resource_tooltip_plugin(tooltip_plugin)

	# Следим за изменениями и перемещениями
	dock.folder_moved.connect(_on_folder_moved)
	dock.files_moved.connect(_on_file_moved)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(_on_filesystem_changed)
	_refresh_tooltips.call_deferred()

	# Добавляем панель «Записки» рядом с «Инспектором», «Узлом» и «Историей»
	memos_dock = IrisMemosDock.new()
	memos_dock.plugin = self
	memos_dock.name = _ui_text('memos_tab') # Имя узла становится названием вкладки
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, memos_dock)


func _exit_tree() -> void: ## Выключение плагина
	var dock: FileSystemDock = EditorInterface.get_file_system_dock()
	remove_context_menu_plugin(context_menu)
	remove_context_menu_plugin(scene_context_menu)
	remove_control_from_docks(memos_dock) # Несохранённые записки запишутся в _exit_tree панели
	memos_dock.queue_free()
	dock.remove_resource_tooltip_plugin(tooltip_plugin)
	dock.folder_moved.disconnect(_on_folder_moved)
	dock.files_moved.disconnect(_on_file_moved)
	EditorInterface.get_resource_filesystem().filesystem_changed.disconnect(_on_filesystem_changed)
	edit_dialog.queue_free()


## Открывает диалог редактирования подсказки для указанного пути
func open_editor(path: String) -> void:
	edit_dialog.title = _ui_text('dialog_title')
	edited_node = null # Редактируем файл или папку, а не узел
	edited_path = _normalize(path)
	note_input.text = get_note(edited_path)
	edit_dialog.popup_centered()


## Открывает диалог редактирования подсказки для узла сцены
func open_node_editor(node: Node) -> void:
	edit_dialog.title = _ui_text('dialog_title')
	edited_node = node
	edited_path = ''
	note_input.text = node.editor_description
	edit_dialog.popup_centered()


## Возвращает перевод интерфейсной строки для текущего языка редактора.
## Русский интерфейс включается для локалей ru*, остальные используют английский.
func _ui_text(key: String) -> String:
	var language: String = 'ru' if TranslationServer.get_locale().begins_with('ru') else 'en'
	return UI_TEXT[language][key]


## Возвращает текст подсказки для пути или пустую строку, если подсказки нет
func get_note(path: String) -> String:
	var entry: Dictionary = _find_entry(path)
	return String(entry.get('text', ''))


## Создаёт, обновляет или удаляет подсказку для пути
func set_note(path: String, text: String) -> void:
	var normalized_path: String = _normalize(path)
	var entry: Dictionary = _find_entry(normalized_path)

	# Пустой текст удаляет подсказку
	if text.is_empty():
		if not entry.is_empty():
			entries.erase(entry)
	elif entry.is_empty():
		entries.append({
			'uid': _get_uid_text(normalized_path),
			'path': normalized_path,
			'text': text,
		})
	else:
		entry['text'] = text

	_reindex()
	_save_notes()


## Ищет запись: сначала по uid, затем по пути. Возвращает пустой словарь, если записи нет
func _find_entry(path: String) -> Dictionary:
	var normalized_path: String = _normalize(path)
	var uid_text: String = _get_uid_text(normalized_path)

	# Основной способ - поиск по uid
	if not uid_text.is_empty() and by_uid.has(uid_text):
		return by_uid[uid_text]

	# Запасной способ - поиск по пути
	if not by_path.has(normalized_path):
		return {}
	var entry: Dictionary = by_path[normalized_path]
	var entry_uid: String = entry['uid']
	if entry_uid == uid_text:
		return entry

	# Старый uid записи всё ещё жив, но принадлежит другому файлу - запись чужая
	if not entry_uid.is_empty() and ResourceUID.has_id(ResourceUID.text_to_id(entry_uid)):
		return {}

	# Файл пересоздан или раньше не имел uid - привязываем запись к текущему uid
	entry['uid'] = uid_text
	_reindex()
	_save_notes()
	return entry


## Возвращает uid файла в текстовом виде или пустую строку (для папок и файлов без uid)
func _get_uid_text(path: String) -> String:
	if DirAccess.dir_exists_absolute(path):
		return '' # У папок uid нет
	var uid: int = ResourceLoader.get_resource_uid(path)
	if uid == ResourceUID.INVALID_ID:
		return ''
	return ResourceUID.id_to_text(uid)


## Приводит записи в соответствие с проектом: обновляет пути по uid и добавляет недостающие uid
func _sync_entries() -> void:
	var changed: bool = false
	for entry: Dictionary in entries:
		var entry_uid: String = entry['uid']

		# Запись с uid: актуализируем запасной путь
		if not entry_uid.is_empty():
			var uid: int = ResourceUID.text_to_id(entry_uid)
			if ResourceUID.has_id(uid):
				var current_path: String = ResourceUID.get_id_path(uid)
				if current_path != entry['path']:
					entry['path'] = current_path
					changed = true
			continue

		# Запись без uid: пробуем его получить (например, после миграции со старого формата)
		var found_uid: String = _get_uid_text(entry['path'])
		if not found_uid.is_empty():
			entry['uid'] = found_uid
			changed = true

	if changed:
		_reindex()
		_save_notes()


## Пересобирает индексы по uid и по пути
func _reindex() -> void:
	by_uid.clear()
	by_path.clear()
	for entry: Dictionary in entries:
		by_path[entry['path']] = entry
		if not String(entry['uid']).is_empty():
			by_uid[entry['uid']] = entry


## Загружает подсказки из JSON-файла (поддерживается и старый формат «путь -> текст»)
func _load_notes() -> void:
	entries.clear()
	if FileAccess.file_exists(NOTES_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(NOTES_PATH))
		if parsed is Dictionary and parsed.has('notes'):
			for item: Variant in parsed['notes']:
				if item is Dictionary:
					entries.append(item)
		elif parsed is Dictionary:
			# Старый формат: переносим записи без uid, он подтянется при синхронизации
			for path: String in parsed:
				entries.append({'uid': '', 'path': path, 'text': parsed[path]})
	_reindex()


## Сохраняет подсказки в JSON-файл
func _save_notes() -> void:
	var file: FileAccess = FileAccess.open(NOTES_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({'notes': entries}, '\t'))


## Убирает завершающий слэш у путей папок (кроме корня)
func _normalize(path: String) -> String:
	if path.length() > 6 and path.ends_with('/'):
		return path.trim_suffix('/')
	return path


## Реакция на обновление файловой системы
func _on_filesystem_changed() -> void:
	_sync_entries()
	_refresh_tooltips()


## Сохраняет подсказки после переноса папки (у папок нет uid, поэтому правим пути вручную)
func _on_folder_moved(old_folder: String, new_folder: String) -> void:
	var old_path: String = _normalize(old_folder)
	var new_path: String = _normalize(new_folder)
	for entry: Dictionary in entries:
		var entry_path: String = entry['path']
		# Затрагиваем саму папку и всё, что лежит внутри
		if entry_path == old_path or entry_path.begins_with(old_path + '/'):
			entry['path'] = new_path + entry_path.substr(old_path.length())
	_reindex()
	_save_notes()
	_refresh_tooltips()


## Сохраняет подсказки после переноса файла без uid
func _on_file_moved(old_file: String, new_file: String) -> void:
	if by_path.has(old_file):
		by_path[old_file]['path'] = new_file
		_reindex()
		_save_notes()


## Сохраняет введённый текст и обновляет тултипы
func _on_dialog_confirmed() -> void:
	var text: String = note_input.text.strip_edges()

	# Пустой путь значит, что редактируется узел: его подсказка хранится в нём самом, а не в JSON
	if edited_path.is_empty():
		if is_instance_valid(edited_node): # Узел могли удалить, пока диалог был открыт
			_set_node_note(edited_node, text)
		return

	set_note(edited_path, text)
	_refresh_tooltips()


## Записывает подсказку в editor_description узла. Тултип в дереве сцены покажет редактор
func _set_node_note(node: Node, text: String) -> void:
	if node.editor_description == text:
		return # Текст не изменился

	# Через историю отмены: работает Ctrl+Z и сцена помечается изменённой
	var undo_redo: EditorUndoRedoManager = get_undo_redo()
	undo_redo.create_action(_ui_text('undo_edit_note'), UndoRedo.MERGE_DISABLE, node)
	undo_redo.add_do_property(node, 'editor_description', text)
	undo_redo.add_undo_property(node, 'editor_description', node.editor_description)
	undo_redo.commit_action()


## Применяет подсказки ко всем деревьям и спискам в панели файлов
func _refresh_tooltips() -> void:
	_apply_to_node(EditorInterface.get_file_system_dock())


## Рекурсивно обходит узлы панели и ставит тултипы
func _apply_to_node(node: Node) -> void:
	if node is Tree:
		var root: TreeItem = node.get_root()
		if root != null:
			_apply_to_tree_item(root)
	elif node is ItemList:
		_apply_to_item_list(node)
	for child: Node in node.get_children():
		_apply_to_node(child)


## Ставит тултипы элементу дерева и его потомкам (только для папок)
func _apply_to_tree_item(item: TreeItem) -> void:
	var meta: Variant = item.get_metadata(0)
	if meta is String and DirAccess.dir_exists_absolute(meta):
		var path: String = _normalize(meta)
		var note: String = get_note(path)
		if not note.is_empty():
			item.set_tooltip_text(0, NOTE_MARKER + note + '\n\n' + path)
		elif item.get_tooltip_text(0).begins_with(NOTE_MARKER):
			item.set_tooltip_text(0, path) # Подсказку удалили - возвращаем обычный тултип
	for child: TreeItem in item.get_children():
		_apply_to_tree_item(child)


## Ставит тултипы папкам в списке файлов
func _apply_to_item_list(list: ItemList) -> void:
	for index: int in list.item_count:
		var meta: Variant = list.get_item_metadata(index)
		if not (meta is String and DirAccess.dir_exists_absolute(meta)):
			continue
		var path: String = _normalize(meta)
		var note: String = get_note(path)
		if not note.is_empty():
			list.set_item_tooltip(index, NOTE_MARKER + note + '\n\n' + path)
		elif list.get_item_tooltip(index).begins_with(NOTE_MARKER):
			list.set_item_tooltip(index, path)


## Пункт контекстного меню «Изменить подсказку…»
class ContextMenu extends EditorContextMenuPlugin:
	var plugin: PathNotesPlugin ## Ссылка на основной плагин

	## Добавляет пункт меню, если выбран ровно один файл или папка
	func _popup_menu(paths: PackedStringArray) -> void:
		if paths.size() == 1:
			add_context_menu_item(plugin._ui_text('edit_note'), _on_item_pressed)

	## Открывает диалог для выбранного пути
	func _on_item_pressed(paths: PackedStringArray) -> void:
		plugin.open_editor(paths[0])


## Пункт контекстного меню дерева сцены «Изменить подсказку…»
class SceneContextMenu extends EditorContextMenuPlugin:
	var plugin: PathNotesPlugin ## Ссылка на основной плагин

	## Добавляет пункт меню, если выбран ровно один узел
	func _popup_menu(paths: PackedStringArray) -> void:
		if paths.size() == 1:
			add_context_menu_item(plugin._ui_text('edit_note'), _on_item_pressed)

	## Открывает диалог для выбранного узла (в callback приходит список узлов)
	func _on_item_pressed(nodes: Array) -> void:
		var node: Node = nodes[0] as Node if not nodes.is_empty() else null
		if node != null:
			plugin.open_node_editor(node)


## Дополняет стандартный тултип файла текстом подсказки
class NoteTooltip extends EditorResourceTooltipPlugin:
	var plugin: PathNotesPlugin ## Ссылка на основной плагин

	## Обрабатываем файлы любого типа
	func _handles(resource_type: String) -> bool:
		return true

	## Добавляет подсказку в начало стандартного тултипа
	func _make_tooltip_for_path(path: String, metadata: Dictionary, base: Control) -> Control:
		var note: String = plugin.get_note(path)
		if note.is_empty():
			return base # Подсказки нет - оставляем стандартный тултип

		# Метка с текстом подсказки
		var note_label: Label = Label.new()
		note_label.text = PathNotesPlugin.NOTE_MARKER + note
		note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_label.custom_minimum_size.x = 300

		# Вставляем метку и разделитель перед стандартным содержимым
		base.add_child(note_label)
		base.move_child(note_label, 0)
		var separator: HSeparator = HSeparator.new()
		base.add_child(separator)
		base.move_child(separator, 1)
		return base
