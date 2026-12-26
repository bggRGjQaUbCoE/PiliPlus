import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:path/path.dart' as path;

sealed class DataSource {
  final String videoSource;
  final String? audioSource;

  DataSource({
    required this.videoSource,
    required this.audioSource,
  });
}

class NetworkSource extends DataSource {
  NetworkSource({
    required super.videoSource,
    required super.audioSource,
    this.videoMirrors = const [],
    this.audioMirrors = const [],
  });

  final Iterable<String> videoMirrors;
  final Iterable<String> audioMirrors;
}

class FileSource extends DataSource {
  final String dir;
  final bool isMp4;

  static FileSource fromEntry(BiliDownloadEntryInfo entry) {
    final dir = entry.entryDirPath;
    final typeTag = entry.typeTag!;
    final isMp4 = entry.mediaType == 1;
    final videoSource = path.join(
      dir,
      typeTag,
      isMp4 ? PathUtils.videoNameType1 : PathUtils.videoNameType2,
    );
    final audioSource = entry.audioOnly || isMp4 || !entry.hasDashAudio
        ? null
        : path.join(dir, typeTag, PathUtils.audioNameType2);
    return ._(
      dir: dir,
      isMp4: isMp4,
      videoSource: videoSource,
      audioSource: audioSource,
    );
  }

  FileSource._({
    required this.dir,
    required this.isMp4,
    required super.videoSource,
    required super.audioSource,
  });
}
