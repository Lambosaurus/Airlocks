extends Item

@onready var feed := $SubViewport as DisplayFeed

func _ready():
	super()
	if item_type is DeviceItem and item_type.device is VideoDevice:
		item_type.device.feed = feed
		item_type.device.reconnect()
