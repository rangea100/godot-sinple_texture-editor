@tool
extends AcceptDialog

@export var palette_button_scene:PackedScene
@onready var select_palettes: VBoxContainer = %SelectPalettes
@onready var color_button_selects: GridContainer = %ColorButtonSelects
@onready var new_name: LineEdit = %NewName
@onready var count: SpinBox = %Count

@onready var delete_dialog: ConfirmationDialog = %DeleteDialog
@onready var delete_dialog_2: ConfirmationDialog = %DeleteDialog2
@onready var png_file_select: FileDialog = %PngFileSelect
@onready var renamed_dialog: ConfirmationDialog = %RenamedDialog
@onready var renamed_edit: LineEdit = %RenamedEdit

var palette_temp:RangeaColorPaletteTemprate
var palette_buttons:Array[Button]
var color_buttons:Array[ColorPickerButton]
var selected_paletts:RangeaColorPalette
func _ready() -> void:
	_load_temp()
	_set_button()



func _load_temp() -> void:
	palette_temp = load("res://addons/simple_texture_editor/colorpaletts/temprate.tres")

func _set_button() -> void:
	palette_buttons = []
	for child in select_palettes.get_children():
		child.queue_free()
	var index:int = 0
	for bu in palette_temp.palettes:
		var button:Button = palette_button_scene.instantiate()
		button.text = bu.name
		select_palettes.add_child(button)
		palette_buttons.append(button)
		button.palette = bu
		button.pressed.connect(_on_button_pressed.bind(button))
	palette_buttons[0].button_pressed = true
	_on_button_pressed(palette_buttons[0])


func _on_button_pressed(button:Button) -> void:
	for b in palette_buttons:
		b.button_pressed = (b == button)
	selected_paletts = button.palette
	_set_count()
	_set_color_button(selected_paletts)


func _set_color_button(palette:RangeaColorPalette) -> void:
	color_buttons = []
	for cb in color_button_selects.get_children():
		cb.queue_free()
	for pa in palette.colors:
		var color_button:ColorPickerButton = ColorPickerButton.new()
		color_button.custom_minimum_size = Vector2(30,30)
		color_button.color = pa
		color_button_selects.add_child(color_button)
		color_buttons.append(color_button)
		color_button.popup_closed.connect(save_palettes)

func save_palettes() -> void:
	selected_paletts.colors = []
	var colors:Array[Color]
	for i in color_buttons:
		colors.append(i.color)
	selected_paletts.colors = colors


func _on_add_button_pressed() -> void:
	if new_name.text == "":
		return
	var new_palette:RangeaColorPalette = RangeaColorPalette.new()
	new_palette.name = new_name.text
	for i in 16:
		new_palette.colors.append(Color("000000"))
	palette_temp.palettes.append(new_palette)
	_set_button()
	new_name.text = ""


func _on_delete_button_pressed() -> void:
	if palette_temp.palettes.size() == 1:
		return
	delete_dialog.dialog_text = "パレット「%s」を削除します。よろしいですか？"% selected_paletts.name
	delete_dialog.popup_centered()


func _on_count_value_changed(value: float) -> void:
	selected_paletts.colors.resize(value)
	_set_color_button(selected_paletts)

func _set_count() -> void:
	count.value = selected_paletts.colors.size()


func _on_delete_dialog_confirmed() -> void:
	delete_dialog_2.popup_centered()



func _on_delete_dialog_2_confirmed() -> void:
	palette_temp.palettes.erase(selected_paletts)
	_set_button()



#----------------------------------------------------
#pngからパレット設定
#-----------------------------------------------------
func _on_palette_png_selected(path:String) -> void:
	var palette:Array[Color] = load_palette_png(path)
	if palette == []:
		return
	selected_paletts.colors = palette
	count.set_value_no_signal(selected_paletts.colors.size())
	_on_count_value_changed(selected_paletts.colors.size())


func load_palette_png(path:String) -> Array[Color]:
	var result:Array[Color] = []

	var img := Image.new()
	var err = img.load(path)

	if err != OK:
		push_error("画像読み込み失敗")
		return result

	for x in img.get_width():
		var color = img.get_pixel(x, 0)
		result.append(color)

	return result


func _on_load_button_pressed() -> void:
	png_file_select.popup_centered()


func _on_rename_button_pressed() -> void:
	renamed_dialog.popup_centered()


func _on_renamed_dialog_confirmed() -> void:
	selected_paletts.name = renamed_edit.text
	_set_button()
