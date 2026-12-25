import 'package:PiliPlus/grpc/bilibili/app/archive/v1.pb.dart'
    as grpc
    show Dimension;
import 'package:PiliPlus/models_new/video/video_detail/dimension.dart';

extension DimensionExt on grpc.Dimension {
  Dimension get toDimension => Dimension(
    rotate: rotate == .ONE,
    width: width.toInt(),
    height: height.toInt(),
  );
}

extension StringExt on String {
  Dimension? get dimension {
    try {
      final params = Uri.parse(this).queryParameters;
      final width = int.parse(params['player_width']!);
      final height = int.parse(params['player_height']!);
      final rotate = params['player_rotate'] == '1';
      return Dimension(rotate: rotate, width: width, height: height);
    } catch (_) {
      return null;
    }
  }
}
