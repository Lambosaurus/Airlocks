class_name VideoDevice
extends Device

var feed: SubViewport

func _init():
	if not feed: feed = SubViewport.new()
