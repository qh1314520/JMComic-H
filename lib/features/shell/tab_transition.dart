import 'package:flutter/widgets.dart';

import '../../ui/theme/page_switch.dart';

/// 每个分支始终保留同一个 Navigator。底栏和全局搜索位于此容器之外。
class TabTransition extends StatelessWidget {
  const TabTransition({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < children.length; i++)
          _Branch(side: (i - index).sign, reduced: reduced, child: children[i]),
      ],
    );
  }
}

class _Branch extends StatefulWidget {
  const _Branch({
    required this.side,
    required this.reduced,
    required this.child,
  });

  final int side;
  final bool reduced;
  final Widget child;

  @override
  State<_Branch> createState() => _BranchState();
}

class _BranchState extends State<_Branch> with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    value: 1,
    animationBehavior: AnimationBehavior.preserve,
  );
  late PageSwitchFrame _to = widget.side == 0
      ? PageSwitchFrame.visible
      : PageSwitchFrame.hidden(widget.side);
  late PageSwitchFrame _from = _to;
  PageSwitchFrame get _frame => _from.towards(_to, _motion.value);

  @override
  void didUpdateWidget(_Branch oldWidget) {
    super.didUpdateWidget(oldWidget);
    final active = widget.side == 0;
    if (active == (oldWidget.side == 0)) return;

    // Preserve both painted values when a running transition is interrupted.
    final current = _frame;
    _from = active && current.opacity == 0
        ? PageSwitchFrame.hidden(oldWidget.side)
        : current;
    _to = active
        ? PageSwitchFrame.visible
        : PageSwitchFrame.hidden(widget.side);
    _motion.duration = widget.reduced
        ? PageSwitchFrame.reduced
        : active
        ? PageSwitchFrame.enter
        : PageSwitchFrame.leave;
    _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.side == 0;
    return AnimatedBuilder(
      animation: _motion,
      child: IgnorePointer(
        ignoring: !active,
        child: ExcludeSemantics(
          excluding: !active,
          child: ExcludeFocus(
            excluding: !active,
            child: TickerMode(enabled: active, child: widget.child),
          ),
        ),
      ),
      builder: (context, child) {
        final frame = _frame;
        return Offstage(
          offstage: !active && frame.opacity == 0,
          child: frame.paint(child, stationary: widget.reduced),
        );
      },
    );
  }
}
