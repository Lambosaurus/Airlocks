class_name FeedOverlay
extends DisplayFeed

# A composable feed layer. Takes a source feed (SubViewport) and renders it as a
# background with UI drawn on top; its own texture is the output feed. Because
# input and output are both SubViewports, layers chain freely — a raw camera can
# be framed here, then embedded inside a GUI display the same way.

@onready var _background := $Background as TextureRect
@onready var _label := $IdentifierLabel as Label

var source: DisplayFeed:
	set(value):
		source = value
		if is_node_ready():
			_apply_source()

var label_text: String:
	set(value):
		label_text = value
		if is_node_ready():
			_label.text = value

func _ready():
	super()  # DisplayFeed enforces UPDATE_ALWAYS on this feed.
	_apply_source()
	_label.text = label_text

func _apply_source():
	if not source:
		_background.texture = null
		return
	# The source is a DisplayFeed, so it keeps itself live — no need to touch it.
	_background.texture = source.get_texture()
