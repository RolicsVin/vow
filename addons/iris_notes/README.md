# Iris Notes

A Godot Editor plugin for adding notes to files, folders, and scene nodes, as well as keeping project-wide memos.

Notes for files and folders appear in editor tooltips. Node notes are stored in the node's `editor_description` property and shown by the Scene dock. The **Memos** dock provides a separate place for free-form notes that are not tied to a particular resource or node.

The plugin interface supports **English and Russian**. It follows the Godot editor locale: Russian is used when the editor locale starts with `ru`; English is used for all other locales.

## Features

- **File and folder notes** — attach a short note through the FileSystem dock's context menu and see it in the resource tooltip.
- **Node notes** — attach a note to a scene node through the Scene dock's context menu. The text is stored in `editor_description`, so it is saved with the scene and supports the editor's undo history (Ctrl+Z).
- **Project memos** — create multiple free-form notes in the **Memos** dock. Memos are saved automatically.
- **Resource-aware storage** — file notes use resource UIDs as their primary identifiers, helping them stay associated with resources after moves or renames. Paths are used as a fallback; folder notes are tracked by path.
- **Russian and English are supported.**

## Requirements

- Godot Engine **4.4** or higher. (Recommended: 4.7.2)
- This is an **EditorPlugin**. It runs inside the Godot editor and does not add runtime functionality to exported games.

## Installation

1. Copy or clone this repository into your project's add-ons directory.
2. Make sure the plugin files are located at:

   ```text
   your_project/
   ├── addons/
   │   └── iris_notes/
   │       ├── plugin.cfg
   │       └── plugin.gd
   └── project.godot
   ```

   The folder name `iris_notes` is important because the plugin stores its data in `res://addons/iris_notes/`.

   To clone directly into the expected folder:

   ```bash
   git clone https://github.com/The-Iris-Studio/iris_notes.git addons/iris_notes
   ```

3. Open the project in Godot.
4. Go to **Project → Project Settings → Plugins**.
5. Find **IrisNotes** and enable it.

## Usage

### Files and folders

1. Open the **FileSystem** dock.
2. Right-click a file or folder.
3. Select **Edit Note…** (or **Изменить подсказку…** when the editor is set to Russian).
4. Enter your note and confirm the dialog.
5. Hover over the resource to see the note in its tooltip.

To change a note, repeat the same steps and edit the existing text. Clear the text to remove the note.

### Scene nodes

1. Open the **Scene** dock.
2. Right-click a node in the scene tree.
3. Select **Edit Note…** (or **Изменить подсказку…** in Russian).
4. Enter your note and confirm the dialog.

The note is stored in the node's `editor_description` property. Godot saves it as part of the scene. Changes are registered in the editor's undo history, so you can undo them with **Ctrl+Z**.

### Project memos

The **Memos** tab (**Записки** in Russian) is added to the right dock area, alongside **Inspector**, **Node**, and **History**.

Memos are free-form project-wide notes that are not tied to a scene, file, folder, or node:

- **New Memo** adds an empty memo at the top of the list.
- Memos are saved automatically shortly after you stop typing.
- The trash button deletes a memo. A non-empty memo requires confirmation before deletion.

## Data storage

The plugin stores its data in the following project-local files:

| Data | Storage |
|---|---|
| File and folder notes | `res://addons/iris_notes/iris_notes.json` |
| Project memos | `res://addons/iris_notes/memos.json` |
| Scene node notes | Node's `editor_description` property, saved as part of the scene |

File and folder note entries contain the note text, the resource UID (when available), and the last known path.

For files, the plugin uses the resource UID as the primary identifier. This helps keep a note attached to the same resource when it is moved or renamed. The path is used as a fallback. Folders do not have resource UIDs, so their notes are tracked by path and updated when the editor reports a folder move.

Memos are stored separately as a list of text entries. Node notes are not stored in either JSON file: they are saved directly in the scene through `editor_description`.

The JSON files are project-local. Include them in version control if you want to share file/folder notes and memos with your team; exclude them if those notes should remain local. Node notes follow the scene files in version control.

## Troubleshooting

- **The plugin does not appear in the Plugins list:** Check that `plugin.cfg` is inside `res://addons/iris_notes/` and that the directory is named `iris_notes`.
- **File or folder notes are not visible:** Make sure the plugin is enabled, then move the pointer over the resource in the FileSystem dock.
- **A note no longer matches a file:** The plugin resolves file notes by UID first. If a resource was replaced with a different resource, its UID may also have changed.
- **A node note is missing:** Check the node's `editor_description` property and make sure the scene containing that node was saved.

## License

See [LICENSE](LICENSE) for license information.
