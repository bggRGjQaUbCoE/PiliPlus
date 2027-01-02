package com.example.piliplus;

/** Own only the window rate written by this player, never a display mode ID. */
final class VideoRateHint {
    private float owned;

    boolean request(float rate, float current, int modeId, boolean foreground, boolean pip) {
        if (!foreground || pip || modeId != 0 || current != owned ||
                !(rate >= 47f && rate <= 144f)) {
            return false;
        }
        owned = rate;
        return true;
    }

    boolean release(float current) {
        boolean clear = owned != 0f && current == owned;
        owned = 0f;
        return clear;
    }
}
