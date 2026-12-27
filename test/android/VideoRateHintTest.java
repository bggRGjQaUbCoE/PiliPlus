package com.example.piliplus;

/** Standalone JVM regression: run with java -ea, no device or Android runtime. */
public final class VideoRateHintTest {
    public static void main(String[] args) {
        VideoRateHint hint = new VideoRateHint();
        assert hint.request(60, 0, 0, true, false);
        assert hint.request(90, 60, 0, true, false);
        assert !hint.request(120, 90, 4, true, false);
        assert hint.release(90);
        assert !hint.release(0);
        assert !hint.request(90, 0, 4, true, false);
        assert !hint.request(90, 60, 0, true, false);
        assert !hint.request(90, 0, 0, true, true);
        assert !hint.request(90, 0, 0, false, false);
        assert !hint.request(Float.NaN, 0, 0, true, false);
        assert !hint.request(30, 0, 0, true, false);
        assert hint.request(120, 0, 0, true, false);
        assert !hint.release(60);
        assert hint.request(120, 0, 0, true, false);
        assert hint.release(120);
        System.out.println("VideoRateHint checks passed");
    }
}
