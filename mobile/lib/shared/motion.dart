import 'package:flutter/material.dart';

/// Fades and lifts [child] into place the first time it is built.
///
/// [order] staggers siblings: each later item starts a little after the one
/// before it, capped so long lists never feel slow. Respects the system
/// "remove animations" setting.
class Reveal extends StatefulWidget {
  const Reveal({required this.child, this.order = 0, super.key});

  final Widget child;
  final int order;

  static const _step = Duration(milliseconds: 55);
  static const _travel = Duration(milliseconds: 380);
  static const _maxStaggered = 8;

  /// Wraps each of [children] in a [Reveal] staggered by its position.
  static List<Widget> staggered(Iterable<Widget> children, {int start = 0}) => [
    for (final (index, child) in children.indexed)
      Reveal(order: start + index, child: child),
  ];

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final int _slot = widget.order.clamp(0, Reveal._maxStaggered);
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Reveal._travel + Reveal._step * _slot,
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      (Reveal._step * _slot).inMicroseconds /
          _controller.duration!.inMicroseconds,
      1,
      curve: Curves.easeOutCubic,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isDismissed) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1;
      } else {
        _controller.forward();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _progress,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: _progress.value,
      child: Transform.translate(
        offset: Offset(0, 18 * (1 - _progress.value)),
        child: child,
      ),
    ),
  );
}

/// Gently shrinks [child] while a finger is held on it, for tactile cards.
///
/// It only listens to pointers, so taps still reach the child's own InkWell.
class Pressable extends StatefulWidget {
  const Pressable({required this.child, this.scale = .965, super.key});

  final Widget child;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;

  void _set(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _pressed ? widget.scale : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

/// Counts up from zero to [value] when first shown.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {this.style, super.key});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value.toDouble()),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 900),
    curve: Curves.easeOutCubic,
    builder: (_, current, _) => Text(current.round().toString(), style: style),
  );
}
