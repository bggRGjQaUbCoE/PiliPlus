import 'package:PiliPlus/models_new/video/video_shot/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seek preview matches original offsets at and between timestamps', () {
    final shot = VideoShotData(
      imgXLen: 10,
      imgYLen: 10,
      imgXSize: 160,
      imgYSize: 90,
      image: [],
      index: [],
    );
    expect(shot.previewIndexAt(0), 0);
    shot.index = [0, 1, 5, 5, 8, 12];
    for (var second = -1; second <= 15; second++) {
      final count = shot.index.where((t) => t <= second).length;
      expect(shot.previewIndexAt(second), count < 2 ? 0 : count - 2);
    }
  });
}
