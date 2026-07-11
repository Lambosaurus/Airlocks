class_name DisplayFeed
extends SubViewport

# The common currency of the display system: cameras produce feeds, overlays and
# GUIs transform them, Displays render them — all as this one type. Also the home
# for display-specific viewport code (e.g. forwarding world-space clicks into an
# interactable panel via push_input).

func _ready():
	# Feeds render to a texture, not the screen, so they must update every frame
	# to stay live once nested behind another feed.
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
