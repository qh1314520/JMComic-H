import 'dart:ui' as ui;

// Match the bar's BackdropFilter with a continuous Gaussian. Reusing this
// texture for every optical ray avoids shifted sharp copies of the page.
Future<ui.Image> createDockFrost(
  ui.Image scene, {
  required double sigma,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawImage(
    scene,
    ui.Offset.zero,
    ui.Paint()
      ..imageFilter = ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: ui.TileMode.clamp,
      ),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(scene.width, scene.height);
  } finally {
    picture.dispose();
  }
}
