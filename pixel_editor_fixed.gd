@tool
extends Control

@onready var pan_root: Control = %PanRoot
@onready var texture_rect: TextureRect = %TextureRect
@onready var load_button: Button = $OpenButton
@onready var save_button: Button = $SaveButton

var load_dialog: EditorFileDialog
var save_dialog: EditorFileDialog

var image: Image
var texture: ImageTexture
var draw_color: Color = Color.WHITE
var pen_size := 1

var is_drawing := false
var zoom := 1.0
const ZOOM_MIN := 0.25
const ZOOM_MAX := 16.0

var is_panning := false
var last_mouse_pos := Vector2.ZERO

# -------------------------------------------------------
func _ready():
	load_dialog = EditorFileDialog.new()
	load_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	load_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	load_dialog.filters = PackedStringArray(["*.png ; PNG Texture"])
	load_dialog.file_selected.connect(_on_file_loaded)
	add_child(load_dialog)

	save_dialog = EditorFileDialog.new()
	save_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	save_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	save_dialog.filters = PackedStringArray(["*.png ; PNG Texture"])
	save_dialog.file_selected.connect(_on_file_saved)
	add_child(save_dialog)

	# texture_rect ではなく pan_root の親（このControl）でイベントを受け取る
	texture_rect.gui_input.connect(_on_texture_gui_input)

# -------------------------------------------------------
# ロード / セーブ
# -------------------------------------------------------
func _on_load_pressed():
	load_dialog.popup_centered(Vector2i(800, 600))

func _on_file_loaded(path: String):
	is_drawing = false
	is_panning = false

	image = Image.load_from_file(path)
	image.convert(Image.FORMAT_RGBA8)

	texture = ImageTexture.create_from_image(image)
	texture_rect.texture = texture
	texture_rect.size = Vector2(image.get_width(), image.get_height())
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE  # サイズを手動管理

	# ビューをリセット
	pan_root.position = Vector2.ZERO
	pan_root.scale    = Vector2.ONE
	zoom = 1.0

func _on_save_pressed():
	if image == null:
		return
	save_dialog.popup_centered(Vector2i(800, 600))

func _on_file_saved(path: String):
	if image == null:
		return
	var save_path := path if path.ends_with(".png") else path + ".png"
	image.save_png(save_path)
	EditorInterface.get_resource_filesystem().scan()

# -------------------------------------------------------
# 入力処理
# -------------------------------------------------------
func _on_texture_gui_input(event: InputEvent):
	if image == null:
		return

	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_set_zoom(zoom * 1.1, event.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				_set_zoom(zoom / 1.1, event.position)
			MOUSE_BUTTON_LEFT:
				is_drawing = event.pressed
				if is_drawing:
					_draw_at(event.position)
			MOUSE_BUTTON_MIDDLE:
				is_panning = event.pressed
				last_mouse_pos = event.position

	elif event is InputEventMouseMotion:
		if is_drawing:
			_draw_at(event.position)
		elif is_panning:
			pan_root.position += event.relative

# -------------------------------------------------------
# ズーム（マウス位置基準）
# -------------------------------------------------------
func _set_zoom(new_zoom: float, mouse_pos_in_texture_rect: Vector2):
	new_zoom = clamp(new_zoom, ZOOM_MIN, ZOOM_MAX)
	if is_equal_approx(new_zoom, zoom):
		return

	# マウスが指している「画像上の点」を固定してズーム
	# mouse_pos_in_texture_rect は texture_rect のローカル座標
	var pivot_image := mouse_pos_in_texture_rect / zoom  # 画像ピクセル座標

	zoom = new_zoom
	pan_root.scale = Vector2.ONE * zoom

	# pan_root の原点を調整して pivot を固定
	# texture_rect は pan_root の子なので、pan_root.position がビューのオフセット
	pan_root.position = mouse_pos_in_texture_rect - pivot_image * zoom

# -------------------------------------------------------
# 描画
# -------------------------------------------------------
func _draw_at(pos_in_texture_rect: Vector2):
	# pos_in_texture_rect は texture_rect のローカル座標
	# pan_root のスケール・位置は texture_rect の親(pan_root)に乗っているので、
	# 画像ピクセル座標 = ローカル座標 / zoom  だけでOK
	# （texture_rect 自体は pan_root 内で position=(0,0) を想定）
	var px := int(pos_in_texture_rect.x / zoom)
	var py := int(pos_in_texture_rect.y / zoom)
	_draw_pixel(px, py)

func _draw_pixel(cx: int, cy: int):
	var w := image.get_width()
	var h := image.get_height()
	for dx in range(-pen_size, pen_size + 1):
		for dy in range(-pen_size, pen_size + 1):
			var px := cx + dx
			var py := cy + dy
			if px < 0 or py < 0 or px >= w or py >= h:
				continue
			image.set_pixel(px, py, draw_color)
	texture.update(image)
