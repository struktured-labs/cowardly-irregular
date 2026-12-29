# Nintendo input audit for #1186

Source review and proposed tests only. No hardware or certification results.

| Device or event | What the game does | What still needs verification |
| --- | --- | --- |
| Pro Controller and a paired Joy-Con device | InputProfileManager selects Nintendo glyphs by name or vendor 057e. Standard profile with Nintendo mode uses east Ⓐ for Confirm and south Ⓑ for Back. | Check both face conventions in Controls and after reconnecting with a menu open. |
| Two separate Joy-Con devices | FieldShoulders requires both shoulders on the same device for Auto-Heal. Two device IDs cannot form that chord. | Check how the platform presents a pair. Do not combine unrelated devices by name. |
| Single Joy-Con | The name selects the Nintendo family. The glyph table assumes a full upright pad and includes Plus, Minus and both triggers. | A horizontal half may lack the pictured button or use a rotated layout. Verify the reported mapping, reachable controls and fallback routes for each half before claiming support. |
| Pause or loss of focus | GameLoop discards pending field shoulders. BattleScene clears a timed speed press. VirtualGamepad already releases touch controls. | Hold L, suspend, release while asleep, resume and press R. Only the companion should open on release. Repeat with battle speed and check the next tap advances once. |

The focused tests are test_nintendo_pad_hints_and_resume.gd, test_a_held_speed_button_slows_the_battle.gd and test_a_browser_pad_is_named_by_its_vendor.gd. They exercise synthetic device names and notifications. Platform pairing, disconnect prompts, resume timing and certification remain open.
