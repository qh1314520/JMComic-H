import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

/// Scale only the menu, never its full-screen dismiss target or background.
class AnchoredMenu<T> extends RawDialogRoute<T> {
  AnchoredMenu({required BuildContext context, required super.pageBuilder})
    : super(
        barrierLabel: MaterialLocalizations.of(context)
            .modalBarrierDismissLabel,
        barrierColor: Colors.transparent,
        transitionDuration: AppMotion.time(context, AppMotion.menu),
        transitionBuilder: (_, _, _, child) => child,
      );

  @override
  Duration get reverseTransitionDuration =>
      transitionDuration == Duration.zero ? Duration.zero : AppMotion.dismiss;
}

class MenuReveal extends StatelessWidget {
  const MenuReveal({
    super.key,
    required this.animation,
    required this.child,
    this.alignment = Alignment.topRight,
  });

  final Animation<double> animation;
  final Alignment alignment;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context)) return child;
    final progress = animation.drive(CurveTween(curve: AppMotion.curve));
    return FadeTransition(
      opacity: progress,
      child: ScaleTransition(
        alignment: alignment,
        scale: Tween(begin: .96, end: 1.0).animate(progress),
        child: child,
      ),
    );
  }
}
