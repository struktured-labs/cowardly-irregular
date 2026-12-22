package com.strukturedlabs.cowardlyirregular;

import android.view.InputDevice;
import android.view.KeyEvent;
import com.godot.game.GodotApp;

public final class TvActivity extends GodotApp {
    // Godot 4.4.1 routes SOURCE_DPAD through its joystick table, which
    // drops unregistered remotes and has no button for DPAD_CENTER.
    @Override
    public boolean dispatchKeyEvent(KeyEvent event) {
        int key = event.getKeyCode();
        boolean direction = key >= KeyEvent.KEYCODE_DPAD_UP && key <= KeyEvent.KEYCODE_DPAD_RIGHT;
        InputDevice device = event.getDevice();
        boolean pad = device != null && (device.supportsSource(InputDevice.SOURCE_GAMEPAD)
                || device.supportsSource(InputDevice.SOURCE_JOYSTICK));
        if (key == KeyEvent.KEYCODE_DPAD_CENTER || key == KeyEvent.KEYCODE_ENTER
                || key == KeyEvent.KEYCODE_BACK || (direction && !pad)) {
            if (key == KeyEvent.KEYCODE_BACK && event.getRepeatCount() > 0) {
                return true;
            }
            event = new KeyEvent(event);
            event.setSource(InputDevice.SOURCE_KEYBOARD);
        }
        return super.dispatchKeyEvent(event);
    }
}
