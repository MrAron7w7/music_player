import 'package:material_ui/material_ui.dart';

/// A single-line title that scrolls gently only when it does not fit.
class MarqueeText extends StatefulWidget {
  const MarqueeText({super.key, required this.text, this.style});

  final String text;
  final TextStyle? style;

  @override
  State<MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<MarqueeText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );
  double _textWidth = 0;
  double _distance = 0;

  @override
  void didUpdateWidget(covariant MarqueeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.style != widget.style) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          textDirection: Directionality.of(context),
          maxLines: 1,
        )..layout();
        final textWidth = painter.width;
        final distance = (textWidth - constraints.maxWidth)
            .clamp(0.0, double.infinity)
            .toDouble();
        if ((_distance - distance).abs() > 1 ||
            (_textWidth - textWidth).abs() > 1) {
          _distance = distance;
          _textWidth = textWidth;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _controller.stop();
            _controller.value = 0;
            if (_distance > 1 && !MediaQuery.disableAnimationsOf(context)) {
              final seconds = (_distance / 22).round().clamp(5, 32).toInt();
              _controller.duration = Duration(seconds: seconds);
              _controller.repeat(reverse: true);
            }
          });
        }
        if (distance <= 1) {
          return Text(
            widget.text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: widget.style,
          );
        }
        return ClipRect(
          child: SizedBox(
            width: constraints.maxWidth,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) => Transform.translate(
                offset: Offset(-distance * _controller.value, 0),
                child: child,
              ),
              child: SizedBox(
                width: textWidth,
                child: Text(
                  widget.text,
                  maxLines: 1,
                  softWrap: false,
                  style: widget.style,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
