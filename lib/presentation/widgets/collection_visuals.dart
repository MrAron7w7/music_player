import 'package:material_ui/material_ui.dart';

import 'album_art.dart';

/// Hero editorial compartido por Favoritos, Historial y Descargas.
///
/// Usa un degradado propio de cada colección y un collage de portadas, sin
/// blur ni animaciones costosas, para mantener el rendimiento de las listas.
class CollectionHero extends StatelessWidget {
  const CollectionHero({
    super.key,
    required this.accent,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.meta,
    this.detail,
    this.covers = const [],
    required this.emptyIcon,
    required this.onPlay,
    required this.onShuffle,
    this.enabled = true,
  });

  final Color accent;
  final String eyebrow;
  final String title;
  final String subtitle;
  final String meta;
  final String? detail;
  final List<String?> covers;
  final IconData emptyIcon;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final deep = Color.lerp(accent, Colors.black, .42)!;
    final deeper = Color.lerp(accent, Colors.black, .84)!;
    final highlight = Color.lerp(accent, Colors.white, .22)!;
    final coverUrls = covers.whereType<String>().toList(growable: false);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: SizedBox(
        height: 252,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [deep, deeper],
            ),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Colors.white.withValues(alpha: .11)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .20),
                blurRadius: 30,
                spreadRadius: -10,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  right: -34,
                  top: -30,
                  child: Icon(
                    emptyIcon,
                    size: 188,
                    color: Colors.white.withValues(alpha: .07),
                  ),
                ),
                Positioned(
                  left: -120,
                  bottom: -160,
                  child: Container(
                    width: 320,
                    height: 320,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          highlight.withValues(alpha: .32),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -18,
                  top: 22,
                  child: _CoverCluster(
                    covers: coverUrls,
                    accent: accent,
                    fallbackIcon: emptyIcon,
                  ),
                ),
                Positioned(
                  left: 20,
                  top: 20,
                  right: 142,
                  bottom: 82,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: highlight,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              eyebrow.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white.withValues(alpha: .74),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.7,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontSize: 27,
                          height: 1.02,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: .68),
                          fontSize: 11,
                          height: 1.3,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white.withValues(alpha: .88),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          detail!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white.withValues(alpha: .54),
                            fontSize: 9.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 16,
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: enabled ? onPlay : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                            disabledBackgroundColor: Colors.white.withValues(
                              alpha: .14,
                            ),
                            disabledForegroundColor: Colors.white.withValues(
                              alpha: .36,
                            ),
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 20),
                          label: const Text(
                            'Reproducir',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 47,
                        height: 47,
                        child: OutlinedButton(
                          onPressed: enabled ? onShuffle : null,
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            foregroundColor: Colors.white,
                            disabledForegroundColor: Colors.white.withValues(
                              alpha: .30,
                            ),
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: .30),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                          child: const Icon(Icons.shuffle_rounded, size: 20),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CoverCluster extends StatelessWidget {
  const _CoverCluster({
    required this.covers,
    required this.accent,
    required this.fallbackIcon,
  });

  final List<String> covers;
  final Color accent;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    if (covers.isEmpty) {
      return SizedBox(
        width: 142,
        height: 174,
        child: Align(
          alignment: const Alignment(.35, 0),
          child: _Sleeve(
            url: null,
            size: 124,
            accent: accent,
            fallbackIcon: fallbackIcon,
          ),
        ),
      );
    }
    final main = covers[0];
    final second = covers.length > 1 ? covers[1] : null;
    final third = covers.length > 2 ? covers[2] : null;
    return SizedBox(
      width: 148,
      height: 174,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (third != null)
            Positioned(
              left: 0,
              top: 66,
              child: Transform.rotate(
                angle: -.15,
                child: _Sleeve(
                  url: third,
                  size: 74,
                  accent: accent,
                  fallbackIcon: fallbackIcon,
                ),
              ),
            ),
          if (second != null)
            Positioned(
              left: 26,
              top: 35,
              child: Transform.rotate(
                angle: .09,
                child: _Sleeve(
                  url: second,
                  size: 91,
                  accent: accent,
                  fallbackIcon: fallbackIcon,
                ),
              ),
            ),
          Positioned(
            right: 0,
            top: 2,
            child: Transform.rotate(
              angle: -.045,
              child: _Sleeve(
                url: main,
                size: 119,
                accent: accent,
                fallbackIcon: fallbackIcon,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Sleeve extends StatelessWidget {
  const _Sleeve({
    required this.url,
    required this.size,
    required this.accent,
    required this.fallbackIcon,
  });

  final String? url;
  final double size;
  final Color accent;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final radius = size * .17;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white.withValues(alpha: .30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .38),
            blurRadius: size * .16,
            spreadRadius: -3,
            offset: Offset(0, size * .09),
          ),
        ],
      ),
      child: url != null
          ? AlbumArt(url: url, size: size - 4, radius: radius - 2)
          : DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(accent, Colors.white, .16)!,
                    Color.lerp(accent, Colors.black, .40)!,
                  ],
                ),
                borderRadius: BorderRadius.circular(radius - 2),
              ),
              child: Center(
                child: Icon(
                  fallbackIcon,
                  size: size * .34,
                  color: Colors.white.withValues(alpha: .72),
                ),
              ),
            ),
    );
  }
}

/// Botón cuadrado usado en las cabeceras de las colecciones.
class CollectionActionButton extends StatelessWidget {
  const CollectionActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final background = active
        ? colors.primary.withValues(alpha: .16)
        : colors.surfaceContainerHighest.withValues(alpha: .55);
    final foreground = active ? colors.primary : colors.onSurfaceVariant;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: onPressed,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: .35),
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: enabled
                  ? foreground
                  : colors.onSurfaceVariant.withValues(alpha: .35),
            ),
          ),
        ),
      ),
    );
  }
}

/// Menú de tres puntos con el mismo lenguaje visual de la cabecera.
class CollectionMenuButton extends StatelessWidget {
  const CollectionMenuButton({
    super.key,
    required this.tooltip,
    required this.items,
    required this.onSelected,
  });

  final String tooltip;
  final List<PopupMenuEntry<String>> items;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopupMenuButton<String>(
      tooltip: tooltip,
      onSelected: onSelected,
      itemBuilder: (_) => items,
      position: PopupMenuPosition.under,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: .55),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: .35),
          ),
        ),
        child: Icon(
          Icons.more_horiz_rounded,
          size: 21,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Estado vacío editorial para las colecciones.
class CollectionEmptyState extends StatelessWidget {
  const CollectionEmptyState({
    super.key,
    required this.accent,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final Color accent;
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final deep = Color.lerp(accent, Colors.black, .38)!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [accent.withValues(alpha: .16), colors.surfaceContainerLow],
          ),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: accent.withValues(alpha: .18)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 34, 24, 26),
          child: Column(
            children: [
              Container(
                width: 86,
                height: 86,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [accent, deep],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: .26),
                      blurRadius: 26,
                      spreadRadius: -4,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Icon(
                  icon,
                  size: 38,
                  color: Colors.white.withValues(alpha: .94),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.6,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  icon: const Icon(Icons.explore_rounded, size: 19),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
