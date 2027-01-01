import 'package:crypto/crypto.dart';

import '../constants/jm_constants.dart';

/// 页面图片被切成 [segmentCount] 条横向长条，按相反顺序存储。
/// 这段算法与 JMComicX `ImageScramble`、jmcomic-app `DescrambleCore` 对齐。
int imageSegmentCount({
  required int albumId,
  required int scrambleId,
  required String filename,
}) {
  if (albumId < scrambleId) return 0;
  if (albumId < JmConstants.scramble268850) return 10;
  final modulo = albumId < JmConstants.scramble421926 ? 10 : 8;
  final hash = md5.convert(filenameBytes('$albumId$filename')).toString();
  final last = hash.codeUnitAt(hash.length - 1);
  return (last % modulo) * 2 + 2;
}

List<int> filenameBytes(String value) => value.codeUnits;

String imageFilename(String url) {
  final uri = Uri.tryParse(url);
  final segment = (uri != null && uri.pathSegments.isNotEmpty)
      ? uri.pathSegments.last
      : url.split('/').last.split('?').first;
  final dot = segment.lastIndexOf('.');
  return dot > 0 ? segment.substring(0, dot) : segment;
}

String imageExtension(String url) {
  final uri = Uri.tryParse(url);
  final segment = (uri != null && uri.pathSegments.isNotEmpty)
      ? uri.pathSegments.last
      : url.split('/').last.split('?').first;
  final dot = segment.lastIndexOf('.');
  return dot >= 0 ? segment.substring(dot + 1).toLowerCase() : '';
}

/// 目标图片中每一段的来源/目标位置。
class ImageSegmentMove {
  const ImageSegmentMove({
    required this.sourceY,
    required this.targetY,
    required this.height,
  });

  final int sourceY;
  final int targetY;
  final int height;
}

List<ImageSegmentMove> imageRestoreMoves(int imageHeight, int segmentCount) {
  if (imageHeight <= 0 || segmentCount <= 1) return const [];
  final band = imageHeight ~/ segmentCount;
  final remainder = imageHeight % segmentCount;
  if (band == 0) return const [];
  return List<ImageSegmentMove>.generate(segmentCount, (index) {
    var height = band;
    var targetY = band * index;
    final sourceY = imageHeight - band * (index + 1) - remainder;
    if (index == 0) {
      height += remainder;
    } else {
      targetY += remainder;
    }
    return ImageSegmentMove(sourceY: sourceY, targetY: targetY, height: height);
  });
}
