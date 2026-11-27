extends RefCounted
## M5D player settings: display (mode, windowed resolution, VSync, interface scale) and the three
## volume levels. Saved to user://settings.cfg (ConfigFile); unknown or invalid values fall back to
## the defaults. Presentation only: nothing here affects the rules.

const AudioSettings = preload("res://scenes/audio/audio_settings.gd")
const KeyBindings = preload("res://scenes/ui/key_bindings.gd")

const DEFAULT_PATH := "user://settings.cfg"

## Fullscreen = exclusive fullscreen; Borderless = a borderless window covering the screen.
enum DisplayMode { FULLSCREEN, BORDERLESS, WINDOWED }
const DISPLAY_NAMES := {DisplayMode.FULLSCREEN: "Fullscreen", DisplayMode.BORDERLESS: "Borderless window", DisplayMode.WINDOWED: "Windowed"}
## Windowed sizes offered (filtered to the screen); fullscreen modes use the desktop resolution.
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
## Interface scale on top of the 1280 x 720 base layout (which already stretches with the window).
## The largest keeps the full HUD (about 940 px wide) inside a 1280 x 720 window (test_app).
const UI_SCALES: Array[float] = [0.8, 0.9, 1.0, 1.15, 1.3]

var path := DEFAULT_PATH
var display_mode: DisplayMode = DisplayMode.FULLSCREEN
var resolution: Vector2i = Vector2i(1280, 720)
var vsync: bool = true
var ui_scale: float = 1.0
var volumes := {AudioSettings.Channel.MUSIC: 1.0, AudioSettings.Channel.AMBIENCE: 1.0, AudioSettings.Channel.SFX: 1.0}
## Custom primary keys {action: physical keycode} (KeyBindings); only keys that differ from the
## defaults are stored. apply_controls() drops invalid or conflicting entries.
var bindings := {}


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return # first launch: defaults
	var mode := int(cfg.get_value("display", "mode", DisplayMode.FULLSCREEN))
	display_mode = mode as DisplayMode if DISPLAY_NAMES.has(mode) else DisplayMode.FULLSCREEN
	var res: Variant = cfg.get_value("display", "resolution", resolution)
	resolution = res if res is Vector2i and RESOLUTIONS.has(res) else Vector2i(1280, 720)
	vsync = bool(cfg.get_value("display", "vsync", true))
	var scale := float(cfg.get_value("display", "ui_scale", 1.0))
	ui_scale = scale if UI_SCALES.has(scale) else 1.0
	for channel in volumes:
		volumes[channel] = clampf(float(cfg.get_value("audio", _key(channel), 1.0)), 0.0, 1.0)
	bindings = {}
	if cfg.has_section("controls"):
		for action in cfg.get_section_keys("controls"):
			bindings[action] = cfg.get_value("controls", action)


func save_settings() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "mode", display_mode)
	cfg.set_value("display", "resolution", resolution)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("display", "ui_scale", ui_scale)
	for channel in volumes:
		cfg.set_value("audio", _key(channel), volumes[channel])
	for action in bindings:
		cfg.set_value("controls", action, bindings[action])
	return cfg.save(path)


func reset_to_defaults() -> void:
	display_mode = DisplayMode.FULLSCREEN
	resolution = Vector2i(1280, 720)
	vsync = true
	ui_scale = 1.0
	for channel in volumes:
		volumes[channel] = 1.0


## Applies the saved key bindings to the InputMap; keeps only the entries that were valid.
func apply_controls() -> void:
	bindings = KeyBindings.apply(bindings)


## Stores the InputMap's current custom keys (after a rebind or reset in Settings).
func capture_controls() -> void:
	bindings = KeyBindings.overrides()


func apply_audio() -> void:
	for channel in volumes:
		AudioSettings.set_volume(channel, volumes[channel])


## Applies display settings to the main window. Headless runs (tests) have no window to change,
## and a game embedded in the editor's Game view cannot change its window (see window_locked()).
func apply_display(window: Window) -> void:
	window.content_scale_factor = ui_scale
	if window_locked():
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	match display_mode:
		DisplayMode.FULLSCREEN:
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		DisplayMode.BORDERLESS:
			window.mode = Window.MODE_FULLSCREEN
		DisplayMode.WINDOWED:
			window.mode = Window.MODE_WINDOWED
			window.borderless = false
			var screen := DisplayServer.window_get_current_screen()
			var usable := DisplayServer.screen_get_usable_rect(screen)
			window.size = Vector2i(mini(resolution.x, usable.size.x), mini(resolution.y, usable.size.y))
			window.position = usable.position + (usable.size - window.size) / 2


## True when the window mode and size cannot be changed: headless runs, and runs embedded in the
## Godot editor's Game view (the editor owns that window; launch the game in its own window or
## turn off "Embed Game on Next Play" to test display modes).
static func window_locked() -> bool:
	return DisplayServer.get_name() == "headless" or embedded_in_editor()


static func embedded_in_editor() -> bool:
	return Engine.is_embedded_in_editor()


## Windowed sizes that fit the current screen (all of them when headless).
static func available_resolutions() -> Array[Vector2i]:
	if DisplayServer.get_name() == "headless":
		return RESOLUTIONS.duplicate()
	var screen := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	var out: Array[Vector2i] = []
	for r in RESOLUTIONS:
		if r.x <= screen.x and r.y <= screen.y:
			out.append(r)
	if out.is_empty():
		out.append(RESOLUTIONS[0])
	return out


static func _key(channel: int) -> String:
	return {AudioSettings.Channel.MUSIC: "music", AudioSettings.Channel.AMBIENCE: "ambience", AudioSettings.Channel.SFX: "sfx"}[channel]
