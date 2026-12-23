package com.strukturedlabs.cowardlyirregular;

import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import com.godot.game.GodotApp;

public final class TvActivity extends GodotApp {
    // A source flag cannot tell a pad from a remote: the TCL TV's "BT_RC923A_B2 Consumer Control",
    // "virtual-remote" and "virtual-search" all claim one. None of them has a stick or a hat.
    private static boolean hasStickAxis(InputDevice device, int axis) {
        return device.getMotionRange(axis, InputDevice.SOURCE_JOYSTICK) != null;
    }

    // Godot 4.4.1 routes SOURCE_DPAD through its joystick table, which
    // drops unregistered remotes and has no button for DPAD_CENTER.
    @Override
    public boolean dispatchKeyEvent(KeyEvent event) {
        int key = event.getKeyCode();
        boolean direction = key >= KeyEvent.KEYCODE_DPAD_UP && key <= KeyEvent.KEYCODE_DPAD_RIGHT;
        InputDevice device = event.getDevice();
        boolean pad = device != null && (hasStickAxis(device, MotionEvent.AXIS_X)
                || hasStickAxis(device, MotionEvent.AXIS_HAT_X));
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
