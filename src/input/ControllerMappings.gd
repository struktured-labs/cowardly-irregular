extends Node

## ControllerMappings - registers SDL gamecontroller mappings for pads Godot's bundled DB lacks.
##
## Godot only normalizes a pad to the JoyButton/JoyAxis constants when SDL has a mapping for its
## GUID. With no mapping `Input.is_joy_known()` is false and Godot reports RAW evdev indices, so
## every constant in project.godot silently points at the wrong physical control. This is invisible
## from the game side: bindings look correct, the pad enumerates, and half the buttons do the wrong
## thing. Registering a mapping fixes every action at once instead of per-profile patching.

## GUID (Linux/SDL) -> full mapping string. Verified against real hardware, never guessed:
## an incorrect mapping is worse than none, because it looks authoritative.
## platform:Linux is DELIBERATE, not an oversight: on web the browser normalizes the pad and Godot's
## bundled "standard,Standard Gamepad Mapping,...,platform:Web" entry already yields these constants.
const MAPPINGS: Array[String] = [
	# 8BitDo Ultimate 2 Wireless Controller, wired "for PC" mode (2dc8:310b) - struktured's primary pad.
	# Verified 2026-07-25 by decoding /proc/bus/input/devices: this pad reports BTN_TL/BTN_TR as raw
	# indices 4/5 (Godot's LEFT/RIGHT_SHOULDER constants are 9/10, which here are the STICK CLICKS),
	# and its left trigger is ABS_Z/axis 2 (Godot expects axis 4, which here is right-stick-Y).
	# Unmapped, that puts Defer on a stick click and lets a right-stick nudge fire a battle action.
	# Layout is identical to SDL's existing "8BitDo Adapter 2" entry (2dc8:3106) - same family, and
	# only the product id differs, which is why the bundled DB misses it.
	"03000000c82d00000b31000014010000,8BitDo Ultimate 2 Wireless Controller,a:b0,b:b1,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,back:b6,start:b7,guide:b8,leftstick:b9,rightstick:b10,lefttrigger:a2,righttrigger:a5,leftx:a0,lefty:a1,rightx:a3,righty:a4,dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,platform:Linux",

	# PowerA Xbox Series X Advantage HE wired (20d6:2079) - struktured's second pad, on moonshot.
	# xpad binds it as "Generic X-Box pad", version 0x0105, and it is NOT in Godot's bundled DB, so
	# Godot reported raw indices: Start (raw 7) missed the game's 6, LB/RB (raw 4/5) read as Back/Guide.
	# Measured 2026-10-01 from /sys/class/input/event14/device/capabilities: key bits 0x130 0x131 0x133
	# 0x134 0x136 0x137 0x13a 0x13b 0x13c 0x13d 0x13e (A B X Y LB RB View Menu Guide L3 R3 -> raw 0..10),
	# abs X Y Z RX RY RZ (raw a0..a5; LT=Z a2, RT=RZ a5) plus HAT0X/HAT0Y (the D-pad, h0).
	"03000000d62000007920000005010000,PowerA Xbox Series X Advantage HE Wired Controller,a:b0,b:b1,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,back:b6,start:b7,guide:b8,leftstick:b9,rightstick:b10,lefttrigger:a2,righttrigger:a5,leftx:a0,lefty:a1,rightx:a3,righty:a4,dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,platform:Linux",

	# SAME PHYSICAL PAD, D-input mode (2dc8:6012). A mode switch changes the product id, so it is a
	# DIFFERENT GUID with a DIFFERENT layout - mapping one mode does nothing for the other.
	# This mode reports 24 buttons and inserts BTN_C (0x132) and BTN_Z (0x135) among the faces, which
	# shifts everything after them by two: unmapped, Godot walks the list ordinally and battle_toggle_auto
	# (button 4) lands under a face button, while L1/R1 land on START/L3. That is the "a face button
	# toggles autobattle" report, and it is a consequence of the extras, not of any binding.
	# Every entry below was measured from /dev/input/event14, struktured pressing each control:
	#   L1 0x136 raw b6 · R1 0x137 raw b7 · L2 0x138 raw b8 · R2 0x139 raw b9
	#   faces: SOUTH b0, EAST b1, NORTH b3, WEST b4   (BTN_C b2 / BTN_Z b5 are unused extras)
	#   Select b10 · Start b11 · Home b12 · L3 b13 · R3 b14
	# Triggers are analog on ABS_BRAKE (a5, L2) and ABS_GAS (a4, R2) - NOT ABS_Z/ABS_RZ, which are the
	# RIGHT STICK here (ABS_Z measured 85..255 on a rightward push). Assuming the usual Z/RZ trigger
	# convention would have bound the right stick to Defer/Advance.
	"03000000c82d00001260000011010000,8BitDo Ultimate 2 Wireless Controller for PC,a:b0,b:b1,x:b4,y:b3,leftshoulder:b6,rightshoulder:b7,lefttrigger:a5,righttrigger:a4,back:b10,start:b11,guide:b12,leftstick:b13,rightstick:b14,leftx:a0,lefty:a1,rightx:a2,righty:a3,dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,platform:Linux",
]

## Android identifies a pad by the first 16 bytes of its NAME (struktured's TCL log: 'virtual-search' is guid
## 7669727475616c2d736561726368), and hands Godot raw buttons 0-3 = KEYCODE_BUTTON_A/B/X/Y, which it takes as south/east/west/north.
const ANDROID_MAPPINGS: Array[String] = [
	# 8BitDo SNES30 over Bluetooth (2820:0009), struktured's TV pad. It sends the letter PRINTED on the button, so A (east)
	# arrives as 0 (south) and X (north) as 2 (west): Confirm and Back were swapped, and Y opened the field menu instead of X.
	# From the TV log of 2026-12-22: A B X Y R1 Start arrive as listed. Select sent nothing in it; L1 was not pressed.
	"38426974646f20534e45533330204761,8Bitdo SNES30 GamePad,b:b0,a:b1,y:b2,x:b3,back:b4,start:b6,leftshoulder:b9,rightshoulder:b10,leftx:a0,lefty:a1,dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,platform:Android",
]

## Modes of a known pad that produce NO gamepad at all, so "my controller is dead" is diagnosable
## instead of mysterious. 2dc8:6013 is the Ultimate 2 asleep in its dock: it enumerates over USB and
## binds usbhid, but its HID report descriptor is pure vendor-defined (06 a0 ff, two 63-byte raw
## reports, zero Generic Desktop usages) so the kernel builds no input device. Power the pad on.
const KNOWN_SILENT_MODES := {
	"2dc8:6013": "8BitDo Ultimate 2 asleep in its dock - exposes only the firmware/config interface. Press Home to power it on.",
}


## Mappings captured in-game land here, so a pad can be added without a code change or a
## rebuild. Shipped MAPPINGS register first and user entries override by GUID — SDL replaces
## by GUID, so a captured entry for the same pad wins on purpose.
const USER_MAPPINGS_PATH := "user://input/controller_mappings.json"


func _ready() -> void:
	register_all()
	if KeyLabel.tv_remote:
		for mapping in ANDROID_MAPPINGS:
			Input.add_joy_mapping(mapping, true)
	register_user_mappings()
	# Pads present at boot never emit joy_connection_changed, so audit them directly.
	for device in Input.get_connected_joypads():
		warn_if_unmapped(device)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)


## Registers every known mapping. Idempotent - SDL replaces by GUID. Returns the count APPLIED.
##
## ⛔ IT USED TO RETURN `MAPPINGS.size()` UNCONDITIONALLY, WHICH MADE ITS OWN GUARD A TAUTOLOGY:
## `assert_eq(register_all(), MAPPINGS.size())` compared a constant to itself, so deleting the
## `add_joy_mapping` call left all 15 arms of test_controller_sdl_mapping_regression GREEN.
## The count is now earned, so that assert means what it says.
##
## And the shipped list is validated like the captured one. This file's header says "an incorrect
## mapping is worse than none, because it looks authoritative" — the validator existed and was
## pointed only at the user file, i.e. at the source this file trusts MORE, not less. A typo while
## editing MAPPINGS is exactly how a verified entry stops being one, and SDL ignores it in silence.
func register_all() -> int:
	var applied := 0
	for mapping in MAPPINGS:
		if not is_wellformed(mapping):
			push_warning("[ControllerMappings] SHIPPED mapping is malformed and was NOT applied: %s" % mapping)
			continue
		Input.add_joy_mapping(mapping, true)
		applied += 1
	print("[ControllerMappings] Registered %d of %d SDL mapping(s)" % [applied, MAPPINGS.size()])
	return applied


## Loads captured mappings from user://. Every failure is LOUD: a silently-skipped file
## presents as "my pad's buttons are still wrong after I mapped it", with nothing in the log.
func register_user_mappings() -> int:
	if not FileAccess.file_exists(USER_MAPPINGS_PATH):
		return 0
	var file := FileAccess.open(USER_MAPPINGS_PATH, FileAccess.READ)
	if file == null:
		push_warning("[ControllerMappings] %s exists but could not be opened (error %d) - captured pad mappings are NOT applied." % [USER_MAPPINGS_PATH, FileAccess.get_open_error()])
		return 0
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		push_warning("[ControllerMappings] %s is not valid JSON (%s) - captured pad mappings are NOT applied." % [USER_MAPPINGS_PATH, json.get_error_message()])
		return 0
	var data = json.data
	if not (data is Array):
		push_warning("[ControllerMappings] %s parsed but its root is not an Array - captured pad mappings are NOT applied." % USER_MAPPINGS_PATH)
		return 0
	var applied := 0
	for entry in data:
		if not (entry is String) or not is_wellformed(entry):
			push_warning("[ControllerMappings] Skipping malformed captured mapping: %s" % str(entry))
			continue
		Input.add_joy_mapping(entry, true)
		applied += 1
	print("[ControllerMappings] Registered %d captured mapping(s) from %s" % [applied, USER_MAPPINGS_PATH])
	return applied


## A mapping needs at least a GUID, a name and one binding, and SDL silently ignores a
## malformed string — so validate before handing it over rather than after.
##
## ⛔ TWO CHECKS THE CALLERS ALREADY ASSUMED WERE HERE. The GUID test was LENGTH ONLY while its
## own guard's message read "GUID must be 32 hex chars", so a 32-character non-hex GUID passed;
## and nothing required a platform clause, which the MAPPINGS docstring above explains is what
## makes an entry apply at all. Both omissions fail the same way SDL does — silently — which is
## precisely the failure this function's docstring says it exists to prevent.
func is_wellformed(mapping: String) -> bool:
	var parts := mapping.split(",")
	if parts.size() < 3:
		return false
	var guid := parts[0].strip_edges()
	if guid.length() != 32 or not guid.is_valid_hex_number():
		return false
	if parts[1].strip_edges() == "":
		return false
	if not mapping.contains("platform:"):
		return false
	return mapping.contains(":")


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	match connected:
		true: warn_if_unmapped(device)
		false: pass


## Loud-fail on an unmapped pad. Silence here reads to the player as "half my buttons are wrong"
## with nothing in the log to explain it - the exact failure that cost a full session to diagnose.
func warn_if_unmapped(device: int) -> void:
	if Input.is_joy_known(device):
		return
	push_warning("[ControllerMappings] '%s' (guid %s) has NO SDL mapping - Godot is reporting RAW device indices, so shoulder, trigger and stick bindings will point at the wrong physical controls. Add a verified entry to ControllerMappings.MAPPINGS." % [Input.get_joy_name(device), Input.get_joy_guid(device)])


## The GUID field of a mapping string (everything before the first comma).
func guid_of(mapping: String) -> String:
	return mapping.split(",")[0]


## True when a mapping for this GUID is registered here.
func has_mapping_for_guid(guid: String) -> bool:
	for mapping in MAPPINGS:
		if guid_of(mapping) == guid:
			return true
	return false
