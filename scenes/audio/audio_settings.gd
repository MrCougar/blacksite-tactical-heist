extends RefCounted
## M5C volume controls, one per audio bus (music, ambience, sound effects incl. interface sounds).
## Values are linear 0..1 (slider-friendly) and default to 1.0; the mix balance between sounds is
## built into the audio director, so 1.0 is the intended level. The M5D settings menu reads and
## writes these; persistence is part of M5D.

enum Channel { MUSIC, AMBIENCE, SFX }

const BUSES := {Channel.MUSIC: &"Music", Channel.AMBIENCE: &"Ambience", Channel.SFX: &"SFX"}
## Below this the bus is muted rather than attenuated.
const MUTE_BELOW := 0.001


## Creates any missing bus (normally they come from res://default_bus_layout.tres).
static func ensure_buses() -> void:
	for channel in BUSES:
		var bus: StringName = BUSES[channel]
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, &"Master")


static func bus_name(channel: Channel) -> StringName:
	return BUSES[channel]


static func set_volume(channel: Channel, linear: float) -> void:
	ensure_buses()
	var index := AudioServer.get_bus_index(BUSES[channel])
	var v := clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(index, v < MUTE_BELOW)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(v, MUTE_BELOW)))


static func get_volume(channel: Channel) -> float:
	ensure_buses()
	var index := AudioServer.get_bus_index(BUSES[channel])
	if AudioServer.is_bus_mute(index):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(index)), 0.0, 1.0)
