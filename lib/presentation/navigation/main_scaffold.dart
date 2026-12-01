import 'dart:ui' show FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/navigation_providers.dart';
import '../../providers/player_providers.dart';
import '../../core/theme/glass/glass_surface.dart';
import '../../core/theme/glass/glass_quality.dart';
import '../../core/theme/glass/glass_components.dart';
import '../screens/home_screen.dart';
import '../screens/library_screen.dart';
import '../screens/search_screen.dart';
import '../screens/settings_screen.dart';
import '../widgets/mini_player.dart';

class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({super.key});

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold> {
  final Set<int> _visitedTabs = {0};
  int _slowFrameCount = 0;
  int _fastFrameCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addTimingsCallback(_onFrameTimings);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeTimingsCallback(_onFrameTimings);
    super.dispose();
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (!mounted || ref.read(glassQualityProvider) != GlassQuality.automatic) {
      return;
    }
    for (final timing in timings) {
      final slow =
          timing.buildDuration > const Duration(milliseconds: 16) ||
          timing.rasterDuration > const Duration(milliseconds: 16);
      if (slow) {
        _slowFrameCount++;
        _fastFrameCount = 0;
      } else {
        _fastFrameCount++;
        _slowFrameCount = 0;
      }
      if (_slowFrameCount >= 12) {
        _slowFrameCount = 0;
        final current = ref.read(adaptiveGlassQualityProvider);
        final next = switch (current) {
          GlassQuality.high => GlassQuality.medium,
          GlassQuality.medium => GlassQuality.low,
          _ => GlassQuality.off,
        };
        if (next != current) {
          ref.read(adaptiveGlassQualityProvider.notifier).state = next;
          if (kDebugMode) {
            debugPrint(
              'GlassQuality adaptó a ${next.label} por frames lentos.',
            );
          }
        }
      } else if (_fastFrameCount >= 300) {
        _fastFrameCount = 0;
        final current = ref.read(adaptiveGlassQualityProvider);
        final next = switch (current) {
          GlassQuality.off => GlassQuality.low,
          GlassQuality.low => GlassQuality.medium,
          // Premium is deliberately opt-in: promoting to it automatically
          // can make shader-heavy lists stutter again on mid-range GPUs.
          _ => GlassQuality.medium,
        };
        ref.read(adaptiveGlassQualityProvider.notifier).state = next;
      }
    }
  }

  Widget _pageFor(int index) => switch (index) {
    0 => const HomeScreen(),
    1 => const SearchScreen(),
    2 => const LibraryScreen(),
    _ => const SettingsScreen(),
  };

  bool _navVisible = true;
  double _lastPixels = 0;

  void _setNavVisible(bool visible) {
    if (_navVisible == visible) return;
    setState(() => _navVisible = visible);
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final pixels = notification.metrics.pixels;
    final delta = pixels - _lastPixels;
    _lastPixels = pixels;
    if (pixels <= 0) {
      _setNavVisible(true);
      return false;
    }
    // Solo ocultamos la cápsula si hay mini reproductor; si no, el usuario se
    // quedaría sin navegación.
    final hasSong = ref.read(currentSongProvider).valueOrNull != null;
    if (delta > 10 && hasSong) {
      _setNavVisible(false);
    } else if (delta < -10) {
      _setNavVisible(true);
    }
    return false;
  }

  void _selectTab(int index, int current) {
    if (index == current) return;
    HapticFeedback.selectionClick();
    _lastPixels = 0;
    if (_visitedTabs.add(index)) setState(() {});
    _setNavVisible(true);
    ref.read(selectedTabProvider.notifier).state = index;
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(selectedTabProvider);
    ref.listen(playbackNoticeProvider, (_, notice) {
      final message = notice.valueOrNull;
      if (message == null) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(GlassSnackBar.create(content: Text(message)));
    });
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final motionDuration = media.disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 240);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (theme.brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarIconBrightness:
                    theme.brightness == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark,
              ),
      child: Scaffold(
        extendBody: true,
        body: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: SafeArea(
            bottom: false,
            child: IndexedStack(
              index: index,
              children: [
                for (var tab = 0; tab < 4; tab++)
                  _visitedTabs.contains(tab)
                      ? _pageFor(tab)
                      : const SizedBox.shrink(),
              ],
            ),
          ),
        ),
        bottomNavigationBar: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            12 + media.viewPadding.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: _navVisible ? 0 : 74),
                duration: motionDuration,
                curve: Curves.easeOutCubic,
                builder: (context, offset, child) => Transform.translate(
                  offset: Offset(0, offset),
                  child: child,
                ),
                child: const MiniPlayer(),
              ),
              const SizedBox(height: 6),
              AnimatedSlide(
                offset: _navVisible ? Offset.zero : const Offset(0, 1.6),
                duration: motionDuration,
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: _navVisible ? 1 : 0,
                  duration: media.disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  child: GlassSurface(
                    radius: 22,
                    child: SizedBox(
                      height: 58,
                      child: _MusicNavigationBar(
                        index: index,
                        onSelected: (i) => _selectTab(i, index),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barra compacta: iconos y etiquetas mantienen visibles los destinos.
class _MusicNavigationBar extends StatelessWidget {
  const _MusicNavigationBar({required this.index, required this.onSelected});

  final int index;
  final ValueChanged<int> onSelected;

  static const _items =
      <({String label, IconData icon, IconData selectedIcon})>[
        (
          label: 'Inicio',
          icon: Icons.home_outlined,
          selectedIcon: Icons.home_rounded,
        ),
        (
          label: 'Buscar',
          icon: Icons.search_outlined,
          selectedIcon: Icons.search_rounded,
        ),
        (
          label: 'Biblioteca',
          icon: Icons.library_music_outlined,
          selectedIcon: Icons.library_music_rounded,
        ),
        (
          label: 'Ajustes',
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings_rounded,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < _items.length; i++)
            Expanded(
              child: _NavDockItem(
                label: _items[i].label,
                icon: _items[i].icon,
                selectedIcon: _items[i].selectedIcon,
                selected: i == index,
                onTap: () => onSelected(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _NavDockItem extends StatelessWidget {
  const _NavDockItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: label,
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: selected ? colors.primaryContainer : Colors.transparent,
        ),
        child: Tooltip(
          message: label,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSwitcher(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    transitionBuilder: (child, animation) => ScaleTransition(
                      scale: animation,
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: Icon(
                      selected ? selectedIcon : icon,
                      key: ValueKey(selected),
                      size: 20,
                      color: selected
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      height: 1,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
