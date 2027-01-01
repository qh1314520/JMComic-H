import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

/// Shared, licensed icon vocabulary for the app's later page migrations.
///
/// These are Flutter Cupertino Icons, not files copied from Apple's Design
/// Resources or SF Symbols. Keep outline/fill variants paired by meaning.
abstract final class AppIcons {
  static const search = CupertinoIcons.search;
  static const browse = CupertinoIcons.compass;
  static const browseSelected = CupertinoIcons.compass_fill;
  static const categories = CupertinoIcons.square_grid_2x2;
  static const categoriesSelected = CupertinoIcons.square_grid_2x2_fill;
  static const bookmark = CupertinoIcons.bookmark;
  static const bookmarkSelected = CupertinoIcons.bookmark_fill;
  static const profile = CupertinoIcons.person_crop_circle;
  static const profileSelected = CupertinoIcons.person_crop_circle_fill;
  static const calendar = CupertinoIcons.calendar;
  static const history = CupertinoIcons.clock;
  static const download = CupertinoIcons.arrow_down_to_line;
  static const book = CupertinoIcons.book;
  static const bookSelected = CupertinoIcons.book_fill;
  static const back = CupertinoIcons.chevron_left;
  static const close = CupertinoIcons.xmark;
  static const more = CupertinoIcons.ellipsis;
  static const check = CupertinoIcons.check_mark;
  static const refresh = CupertinoIcons.arrow_clockwise;
  static const copy = CupertinoIcons.doc_on_doc;
  static const compose = CupertinoIcons.pencil;
  static const previous = CupertinoIcons.chevron_left;
  static const next = CupertinoIcons.chevron_right;
  static const readerSettings = CupertinoIcons.slider_horizontal_3;
  static const readerChapters = CupertinoIcons.list_bullet;
  static const readerContinuous = CupertinoIcons.arrow_up_arrow_down;
  static const readerPaged = CupertinoIcons.arrow_left_right;
  static const favorite = CupertinoIcons.heart;
  static const favoriteSelected = CupertinoIcons.heart_fill;
  static const filter = CupertinoIcons.line_horizontal_3_decrease;
  static const list = CupertinoIcons.list_bullet;
  static const play = CupertinoIcons.play_arrow;
  static const pause = CupertinoIcons.pause;
  static const reply = CupertinoIcons.reply;
  static const information = CupertinoIcons.info_circle;
  static const settings = CupertinoIcons.gear;
  static const lightAppearance = CupertinoIcons.sun_max;
  static const darkAppearance = CupertinoIcons.moon;
  static const add = CupertinoIcons.plus;
  static const remove = CupertinoIcons.minus;
  static const unavailable = CupertinoIcons.exclamationmark_circle;
}

/// A consistent rendering entry point. Interactive controls should still set
/// their button semantics and localized labels at the call site.
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.data, {
    super.key,
    this.size = 22,
    this.color,
    this.semanticLabel,
  });

  final IconData data;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) =>
      Icon(data, size: size, color: color, semanticLabel: semanticLabel);
}
