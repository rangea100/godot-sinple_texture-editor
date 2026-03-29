@tool
extends Control

# -----------------------------------------------------------
# 定数
# -----------------------------------------------------------
const MIN_CANVAS := 4
const MAX_CANVAS := 128
const DEFAULT_W  := 32
const DEFAULT_H  := 32
const CELL_SIZE_MIN := 2
const CELL_SIZE_MAX := 64
var cell_size := 16
# チェック柄の1マスサイズ（ピクセル単位）
var CHECKER_SIZE :float= 8
const CHECKER_A    := Color(0.75, 0.75, 0.75, 1.0)
const CHECKER_B    := Color(0.55, 0.55, 0.55, 1.0)

const PALETTE_COLORS: Array[Color] = [
	Color.BLACK,        Color.WHITE,
	Color("#222034"),   Color("#45283c"),
	Color("#6b2643"),   Color("#c34b4b"),
	Color("#d95763"),   Color("#fb9f47"),
	Color("#ffd700"),   Color("#99e550"),
	Color("#36c15c"),   Color("#0b8e5e"),
	Color("#1a5276"),   Color("#3b9ae1"),
	Color("#a2d4f5"),   Color("#6f4e7c"),
]

var paletts:Array[RangeaColorPalette]
var default_palettes:RangeaColorPalette
var default_index:int
var select_palette:RangeaColorPalette
# -----------------------------------------------------------
# ツール列挙
# -----------------------------------------------------------
enum Tool { PEN, ERASER, FILL }
enum Shape { CIRCLE, SQUARE}
# -----------------------------------------------------------
# 状態
# -----------------------------------------------------------
var canvas_w    := DEFAULT_W
var canvas_h    := DEFAULT_H
var pixels      := PackedColorArray()
var cur_color   := Color.BLACK
var cur_tool    := Tool.PEN
var show_grid   := true
var drawing     := false
var _ctrl_erasing := false   # Ctrl中の一時消しゴム
var _editor_interface: EditorInterface

# -----------------------------------------------------------
# Undo/Redo
# -----------------------------------------------------------
var _undo_redo: EditorUndoRedoManager
var _stroke_snapshot: PackedColorArray
var _last_draw_pos: Vector2i = Vector2i(-1, -1)

# -----------------------------------------------------------
# UIノード参照
# -----------------------------------------------------------
@onready var _canvas_panel:  Panel            = $VBox/Main/CanvasScroll/CanvasPanel
@onready var _canvas_scroll: ScrollContainer  = $VBox/Main/CanvasScroll
@onready var _color_rect:    ColorRect        = $VBox/Toolbar/ColorPreview
@onready var _size_w:        SpinBox          = $VBox/Toolbar/SizeW
@onready var _size_h:        SpinBox          = $VBox/Toolbar/SizeH
@onready var _tool_pen:      Button           = $VBox/Toolbar/ToolPen
@onready var _tool_eraser:   Button           = $VBox/Toolbar/ToolEraser
@onready var _tool_fill:     Button           = $VBox/Toolbar/ToolFill
@onready var _grid_btn:      Button           = $VBox/Toolbar/GridBtn
@onready var _load_btn:      Button           = $VBox/Toolbar/LoadBtn
@onready var _export_btn:    Button           = $VBox/Toolbar/ExportBtn
@onready var _palette_grid:  GridContainer    = %PaletteGrid
@onready var _custom_color:  ColorPickerButton = $VBox/Main/Sidebar/CustomColor
@onready var _palette_select_button: OptionButton = $VBox/Main/Sidebar/PaletteSelectButton
@onready var _tool_setting: HBoxContainer = %ToolSetting
@onready var _shape_button: OptionButton = %ShapeButton
@onready var _tickness: SpinBox = %Tickness
@onready var _tickness_slider: HSlider = %TicknessSlider
@onready var _palette_setting: AcceptDialog = %PaletteSetting

# -----------------------------------------------------------
func set_editor_interface(ei: EditorInterface) -> void:
	_editor_interface = ei
	_undo_redo = ei.get_editor_undo_redo()

func _ready() -> void:
	_canvas_panel.focus_mode = Control.FOCUS_CLICK
	default_palettes = load("res://addons/simple_texture_editor/colorpaletts/default.tres")
	_init_pixels()
	_load_paletts()
	_add_pallets_button()
	_palette_select_button.select(default_index)
	_on_palette_selected(default_index)
	_update_canvas_size_ui()
	_connect_signals()
	_canvas_panel.queue_redraw()

# -----------------------------------------------------------
# 初期化
# -----------------------------------------------------------
func _init_pixels() -> void:
	pixels.resize(canvas_w * canvas_h)
	# 透過（アルファ0）で初期化
	pixels.fill(Color(0.0, 0.0, 0.0, 0.0))

func _build_palette() -> void:
	for child in _palette_grid.get_children():
		child.queue_free()
	var palette:Array[Color] = select_palette.colors
	for c in palette:
		var btn := ColorRect.new()
		btn.color = c
		btn.custom_minimum_size = Vector2(20, 20)
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.gui_input.connect(_on_palette_cell_input.bind(c))
		_palette_grid.add_child(btn)

func _update_canvas_size_ui() -> void:
	_size_w.value = canvas_w
	_size_h.value = canvas_h
	_canvas_panel.custom_minimum_size = Vector2(canvas_w * cell_size, canvas_h * cell_size)
	_canvas_panel.size = _canvas_panel.custom_minimum_size

func _connect_signals() -> void:
	_canvas_panel.draw.connect(_on_canvas_draw)
	_canvas_panel.gui_input.connect(_on_canvas_input)
	_tool_pen.pressed.connect(func(): _set_tool(Tool.PEN))
	_tool_eraser.pressed.connect(func(): _set_tool(Tool.ERASER))
	_tool_fill.pressed.connect(func(): _set_tool(Tool.FILL))
	_grid_btn.toggled.connect(func(v): show_grid = v; _canvas_panel.queue_redraw())
	_load_btn.pressed.connect(_open_load_dialog)
	_export_btn.pressed.connect(_export_png)
	_size_w.value_changed.connect(func(v): _resize_canvas(int(v), canvas_h))
	_size_h.value_changed.connect(func(v): _resize_canvas(canvas_w, int(v)))
	_custom_color.color_changed.connect(func(c): _pick_color(c))
	_palette_select_button.item_selected.connect(_on_palette_selected)
	_tickness.share(_tickness_slider)
# -----------------------------------------------------------
# 描画
# -----------------------------------------------------------
func _on_canvas_draw() -> void:
	var total_w := canvas_w * cell_size
	var total_h := canvas_h * cell_size
	CHECKER_SIZE = cell_size/2
	# --- チェック柄の背景（透過部分を示す） ---
	for cy in canvas_h:
		for cx in canvas_w:
			for i in range(4):
				var bg = CHECKER_A if int(abs(i - 1.5) < 1) else CHECKER_B
				var cheke_x:int = (cx +((i%2)/2.0)) * cell_size
				var cheke_y:int = (cy + ((i/2)/2.0)) * cell_size
				_canvas_panel.draw_rect(Rect2(cheke_x,cheke_y,CHECKER_SIZE,CHECKER_SIZE),bg)
			#var checker_x := int(cx * cell_size / CHECKER_SIZE)
			#var checker_y := int(cy * cell_size / CHECKER_SIZE)
			#var bg := CHECKER_A if (checker_x + checker_y) % 2 == 0 else CHECKER_B
			#_canvas_panel.draw_rect(
				#Rect2(cx * cell_size, cy * cell_size, cell_size, cell_size),
				#bg
			#)

	# --- ピクセル描画（アルファブレンド） ---
	for y in canvas_h:
		for x in canvas_w:
			var c: Color = pixels[y * canvas_w + x]
			if c.a > 0.0:
				_canvas_panel.draw_rect(
					Rect2(x * cell_size, y * cell_size, cell_size, cell_size),
					c
				)

	# --- グリッド ---
	if show_grid:
		var grid_col := Color(1.0, 1.0, 1.0, 0.525)
		for x in canvas_w + 1:
			_canvas_panel.draw_line(
				Vector2(x * cell_size, 0),
				Vector2(x * cell_size, total_h),
				grid_col
			)
		for y in canvas_h + 1:
			_canvas_panel.draw_line(
				Vector2(0, y * cell_size),
				Vector2(total_w, y * cell_size),
				grid_col
			)

# -----------------------------------------------------------
# 入力
# -----------------------------------------------------------
func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton

		# Ctrl + スクロールでズーム
		if mb.ctrl_pressed:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_set_cell_size(cell_size + 2)
				return
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_set_cell_size(cell_size - 2)
				return

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_stroke_snapshot = pixels.duplicate()
				_last_draw_pos = Vector2i(-1, -1)
				drawing = true
				_apply_tool(mb.position)
			else:
				if drawing:
					drawing = false
					_commit_stroke()

	elif event is InputEventKey:
		# Ctrl を押した/離したタイミングで一時消しゴム切り替え
		if event.keycode == KEY_CTRL or event.keycode == KEY_META:
			if cur_tool == Tool.PEN:
				_ctrl_erasing = event.pressed
				_tool_pen.button_pressed    = not _ctrl_erasing
				_tool_eraser.button_pressed = _ctrl_erasing

	elif event is InputEventMouseMotion and drawing:
		_apply_tool(event.position)

func _commit_stroke() -> void:
	if _undo_redo == null:
		return
	if pixels == _stroke_snapshot:
		return
	var after  := pixels.duplicate()
	var before := _stroke_snapshot.duplicate()
	_undo_redo.create_action("Pixel Draw")
	_undo_redo.add_do_method(self, "_apply_pixels", after)
	_undo_redo.add_undo_method(self, "_apply_pixels", before)
	_undo_redo.commit_action(false)

func _apply_pixels(p: PackedColorArray) -> void:
	pixels = p.duplicate()
	_canvas_panel.queue_redraw()

func _apply_tool(pos: Vector2) -> void:
	var cx := int(pos.x / cell_size)
	var cy := int(pos.y / cell_size)
	cx = clamp(cx, 0, canvas_w - 1)
	cy = clamp(cy, 0, canvas_h - 1)

	var effective_tool := Tool.ERASER if _ctrl_erasing else cur_tool

	match effective_tool:
		Tool.FILL:
			_flood_fill(cx, cy, cur_color)
			_last_draw_pos = Vector2i(cx, cy)
			return
		Tool.PEN, Tool.ERASER:
			var c := cur_color if effective_tool == Tool.PEN else Color(0, 0, 0, 0)
			if _last_draw_pos.x >= 0:
				_bresenham(_last_draw_pos.x, _last_draw_pos.y, cx, cy, c)
			else:
				_stamp(cx, cy, c)
			_last_draw_pos = Vector2i(cx, cy)
	_canvas_panel.queue_redraw()
func _set_cell_size(new_size: int) -> void:
	cell_size = clamp(new_size, CELL_SIZE_MIN, CELL_SIZE_MAX)
	_canvas_panel.custom_minimum_size = Vector2(canvas_w * cell_size, canvas_h * cell_size)
	_canvas_panel.size = _canvas_panel.custom_minimum_size
	_canvas_panel.queue_redraw()
# -----------------------------------------------------------
# ブレゼンハム直線
# -----------------------------------------------------------
func _bresenham(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	var dx := absi(x1 - x0)
	var dy := absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx - dy
	while true:
		_stamp(x0, y0, c)
		if x0 == x1 and y0 == y1:
			break
		var e2 := err * 2
		if e2 > -dy:
			err -= dy
			x0  += sx
		if e2 < dx:
			err += dx
			y0  += sy
# 形状・太さに応じて中心 (cx,cy) 周辺をまとめて塗る
func _stamp(cx: int, cy: int, c: Color) -> void:
	var thickness: int = int(_tickness.value)
	var use_circle: bool = _shape_button.selected == Shape.CIRCLE

	if thickness <= 1:
		_set_pixel(cx, cy, c)
		return

	var r_neg := -(thickness / 2)
	var r_pos := (thickness - 1) / 2
	var radius := float(thickness) / 2.0  # ← 閾値を thickness/2 に変更

	for dy in range(r_neg, r_pos + 1):
		for dx in range(r_neg, r_pos + 1):
			if use_circle:
				# 中心を格子の中央(0.5オフセット)基準で距離計算
				var fx := float(dx) + 0.5
				var fy := float(dy) + 0.5
				if sqrt(fx * fx + fy * fy) <= radius:
					_set_pixel(cx + dx, cy + dy, c)
			else:
				_set_pixel(cx + dx, cy + dy, c)
func _set_pixel(x: int, y: int, c: Color) -> void:
	if x < 0 or x >= canvas_w or y < 0 or y >= canvas_h:
		return
	pixels[y * canvas_w + x] = c

func _flood_fill(sx: int, sy: int, new_col: Color) -> void:
	var target := pixels[sy * canvas_w + sx]
	if target == new_col:
		return
	var stack := [[sx, sy]]
	while stack.size() > 0:
		var p := stack.pop_back()
		var x: int = p[0]
		var y: int = p[1]
		if x < 0 or x >= canvas_w or y < 0 or y >= canvas_h:
			continue
		if pixels[y * canvas_w + x] != target:
			continue
		pixels[y * canvas_w + x] = new_col
		stack.append([x+1, y]); stack.append([x-1, y])
		stack.append([x, y+1]); stack.append([x, y-1])
	_canvas_panel.queue_redraw()

# -----------------------------------------------------------
# パレット
# -----------------------------------------------------------
func _on_palette_cell_input(event: InputEvent, c: Color) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_pick_color(c)

func _pick_color(c: Color) -> void:
	cur_color = c
	_color_rect.color = c

# -----------------------------------------------------------
# ツール切り替え
# -----------------------------------------------------------
func _set_tool(t: Tool) -> void:
	cur_tool = t
	_tool_pen.button_pressed    = (t == Tool.PEN)
	_tool_eraser.button_pressed = (t == Tool.ERASER)
	_tool_fill.button_pressed   = (t == Tool.FILL)
	if cur_tool == Tool.FILL:
		_tool_setting.visible = false
	else:
		_tool_setting.visible = true
# -----------------------------------------------------------
# キャンバスリサイズ
# -----------------------------------------------------------
func _resize_canvas(new_w: int, new_h: int) -> void:
	new_w = clamp(new_w, MIN_CANVAS, MAX_CANVAS)
	new_h = clamp(new_h, MIN_CANVAS, MAX_CANVAS)
	var new_pixels := PackedColorArray()
	new_pixels.resize(new_w * new_h)
	new_pixels.fill(Color(0, 0, 0, 0))
	for y in min(canvas_h, new_h):
		for x in min(canvas_w, new_w):
			new_pixels[y * new_w + x] = pixels[y * canvas_w + x]
	pixels   = new_pixels
	canvas_w = new_w
	canvas_h = new_h
	_update_canvas_size_ui()
	_canvas_panel.queue_redraw()

# -----------------------------------------------------------
# PNG ロード
# -----------------------------------------------------------
func _open_load_dialog() -> void:
	var dialog := EditorFileDialog.new()
	dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	dialog.access   = EditorFileDialog.ACCESS_FILESYSTEM
	dialog.filters  = PackedStringArray(["*.png ; PNG Image"])
	dialog.title    = "Load PNG"
	add_child(dialog)
	dialog.popup_centered(Vector2i(800, 600))
	dialog.file_selected.connect(func(path: String):
		_load_png(path)
		dialog.queue_free()
	)
	dialog.canceled.connect(func(): dialog.queue_free())

func _load_png(path: String) -> void:
	var img := Image.load_from_file(path)
	if img == null:
		push_error("PixelEditor: failed to load " + path)
		return
	img.convert(Image.FORMAT_RGBA8)
	canvas_w = img.get_width()
	canvas_h = img.get_height()
	pixels.resize(canvas_w * canvas_h)
	for y in canvas_h:
		for x in canvas_w:
			pixels[y * canvas_w + x] = img.get_pixel(x, y)
	_update_canvas_size_ui()
	_canvas_panel.queue_redraw()

# -----------------------------------------------------------
# PNG 書き出し
# -----------------------------------------------------------
func _export_png() -> void:
	var img := Image.create(canvas_w, canvas_h, false, Image.FORMAT_RGBA8)
	for y in canvas_h:
		for x in canvas_w:
			img.set_pixel(x, y, pixels[y * canvas_w + x])

	var dialog := EditorFileDialog.new()
	dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	dialog.access   = EditorFileDialog.ACCESS_FILESYSTEM
	dialog.filters  = PackedStringArray(["*.png ; PNG Image"])
	dialog.title    = "Export PNG"
	add_child(dialog)
	dialog.popup_centered(Vector2i(800, 600))
	dialog.file_selected.connect(func(path: String):
		var save_path := path if path.ends_with(".png") else path + ".png"
		img.save_png(save_path)
		if _editor_interface:
			_editor_interface.get_resource_filesystem().scan()
		dialog.queue_free()
	)
	dialog.canceled.connect(func(): dialog.queue_free())


#

func _load_paletts():
	var paletes_temp:RangeaColorPaletteTemprate = load("res://addons/simple_texture_editor/colorpaletts/temprate.tres")
	paletts = paletes_temp.palettes
	default_index = paletts.find(default_palettes)

func _add_pallets_button() -> void:
	_palette_select_button.clear()
	for i in paletts:
		_palette_select_button.add_item(i.name)

func _on_palette_selected(index:int) -> void:
	select_palette = paletts[index]
	_build_palette()


func _on_palette_setting_open_pressed() -> void:
	_palette_setting.popup_centered()


func _on_palette_setting_confirmed() -> void:
	paletts = _palette_setting.palette_temp.palettes
	_add_pallets_button()
