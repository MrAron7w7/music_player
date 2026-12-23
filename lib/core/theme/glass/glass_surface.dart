import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;
import 'package:material_ui/material_ui.dart';

import 'glass_quality.dart';
import 'glass_theme.dart';

class GlassSurface extends ConsumerWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius,
    this.quality,
    this.padding,
    this.tintColor,
  });
  final Widget child;
  final double? radius;
  final GlassQuality? quality;
  final EdgeInsetsGeometry? padding;
  final Color? tintColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final enabled = ref.watch(glassEnabledProvider);
    final appearance = ref.watch(glassAppearanceProvider);
    final preference = ref.watch(glassQualityProvider);
    var resolvedQuality = preference == GlassQuality.automatic
        ? ref.watch(adaptiveGlassQualityProvider)
        : preference;
    // Local surfaces may cap effects, but never override a more restrictive
    // global choice such as Low or Off.
    if (quality != null && quality!.rank < resolvedQuality.rank) {
      resolvedQuality = quality!;
    }
    final tokens = theme.extension<GlassTheme>() ?? const GlassTheme();
    final dark = tintColor != null
        ? tintColor!.computeLuminance() < .35
        : theme.brightness == Brightness.dark;
    final corner = radius ?? tokens.radius;
    final highContrast = MediaQuery.highContrastOf(context);
    final opaque =
        !enabled || resolvedQuality == GlassQuality.off || highContrast;
    final opacity = switch (resolvedQuality) {
      GlassQuality.high =>
        dark ? tokens.highDarkOpacity : tokens.highLightOpacity,
      GlassQuality.medium ||
      GlassQuality.automatic => dark ? tokens.darkOpacity : tokens.lightOpacity,
      GlassQuality.low => dark ? tokens.lowDarkOpacity : tokens.lowLightOpacity,
      GlassQuality.off => 1.0,
    };
    if (!opaque) {
      final libraryQuality = switch (resolvedQuality) {
        GlassQuality.high => liquid.GlassQuality.premium,
        GlassQuality.medium ||
        GlassQuality.automatic => liquid.GlassQuality.standard,
        GlassQuality.low || GlassQuality.off => liquid.GlassQuality.minimal,
      };
      final baseSettings = appearance == GlassAppearance.clear
          ? liquid.LiquidGlassSettings.ios26Clear
          : liquid.LiquidGlassSettings.ios26(context);
      final settings = tintColor == null
          ? baseSettings
          : baseSettings.copyWith(
              glassColor: tintColor!.withValues(
                alpha: appearance == GlassAppearance.clear ? .12 : .30,
              ),
            );
      return RepaintBoundary(
        child: liquid.GlassContainer(
          useOwnLayer: true,
          quality: libraryQuality,
          settings: settings,
          shape: liquid.LiquidRoundedSuperellipse(borderRadius: corner),
          clipBehavior: Clip.antiAlias,
          color: appearance == GlassAppearance.clear
              ? Colors.transparent
              : (tintColor ?? theme.colorScheme.surface).withValues(
                  alpha: dark ? .34 : .50,
                ),
          child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
        ),
      );
    }
    final borderColor = (dark ? Colors.white : Colors.black).withValues(
      alpha: highContrast ? .82 : .28,
    );
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(corner),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .22 : .10),
              blurRadius: 18,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(corner),
          child: _decoration(
            theme,
            tokens,
            corner,
            opaque,
            opacity,
            borderColor,
            highContrast,
            tintColor,
          ),
        ),
      ),
    );
  }

  Widget _decoration(
    ThemeData theme,
    GlassTheme tokens,
    double corner,
    bool opaque,
    double opacity,
    Color borderColor,
    bool highContrast,
    Color? tintColor,
  ) => DecoratedBox(
    decoration: BoxDecoration(
      color: (tintColor ?? theme.colorScheme.surface).withValues(
        alpha: opaque ? 1 : opacity,
      ),
      gradient: opaque
          ? null
          : LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: highContrast ? 0 : .20),
                Colors.white.withValues(alpha: .015),
              ],
            ),
      borderRadius: BorderRadius.circular(corner),
      border: Border.all(
        color: borderColor,
        width: highContrast ? tokens.borderWidth * 1.5 : tokens.borderWidth,
      ),
    ),
    child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
  );
}

class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onPressed,
    this.borderRadius,
  });
  final Widget child;
  final VoidCallback? onPressed;
  final BorderRadius? borderRadius;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;
  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  void _setPressed(bool value) {
    if (_reduceMotion) value = false;
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => _setPressed(true),
    onTapUp: (_) => _setPressed(false),
    onTapCancel: () => _setPressed(false),
    onTap: widget.onPressed,
    child: AnimatedScale(
      scale: _pressed ? .96 : 1,
      duration: _reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 130),
      child: widget.child,
    ),
  );
}
