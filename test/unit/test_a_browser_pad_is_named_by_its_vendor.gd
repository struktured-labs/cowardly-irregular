extends GutTest

## On the web build Godot names a pad by the browser's gamepad.id, not SDL's name. Chrome reports a
## DualShock 4 as "Wireless Controller (STANDARD GAMEPAD Vendor: 054c ...)" and Firefox as
## "054c-09cc-Wireless Controller"; Joy-Cons arrive as "Joy-Con L+R (... Vendor: 057e ...)". None
## carried a family word, so a PlayStation or Joy-Con player on web was shown Xbox buttons.

const WEB_IDS := {
	"Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 09cc)": "playstation",
	"054c-09cc-Wireless Controller": "playstation",
	"054c-05c4-Wireless Controller": "playstation",
	"Joy-Con L+R (STANDARD GAMEPAD Vendor: 057e Product: 200e)": "nintendo",
	"057e-200e-Joy-Con L+R": "nintendo",
	"DualSense Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 0ce6)": "playstation",
	"Pro Controller (STANDARD GAMEPAD Vendor: 057e Product: 2009)": "nintendo",
	"Xbox 360 Controller (XInput STANDARD GAMEPAD)": "xbox",
	"Xbox Wireless Controller (STANDARD GAMEPAD Vendor: 045e Product: 0b13)": "xbox",
	"045e-0b13-Xbox Wireless Controller": "xbox",
}


func test_a_browser_pad_id_names_its_family() -> void:
	for id in WEB_IDS:
		assert_eq(InputProfileManager.face_family_for_device(id), WEB_IDS[id],
			"'%s' is a %s pad as a browser reports it, so its buttons must be named that way" % [id, WEB_IDS[id]])


## Control: the desktop (SDL) names keep their families, so the vendor rows add and replace nothing.
func test_desktop_names_are_unchanged() -> void:
	assert_eq(InputProfileManager.face_family_for_device("PS4 Controller"), "playstation")
	assert_eq(InputProfileManager.face_family_for_device("Nintendo Switch Pro Controller"), "nintendo")
	assert_eq(InputProfileManager.face_family_for_device("Xbox Series X Controller"), "xbox")
	assert_eq(InputProfileManager.face_family_for_device(""), "xbox")
