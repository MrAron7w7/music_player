import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'presentation/widgets/home_widget_sync.dart';
import 'presentation/widgets/permission_onboarding.dart';
import 'presentation/widgets/update_check_host.dart';
import 'providers/player_providers.dart';
import 'providers/settings_providers.dart';
import 'router/app_router.dart';

class MusicApp extends ConsumerWidget {
  const MusicApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dynamicTheme = ref.watch(dynamicThemeProvider);
    final albumColor = dynamicTheme
        ? ref.watch(albumArtColorProvider).valueOrNull
        : null;
    ThemeData glassAwareTheme(ThemeData base) => base.copyWith(
      snackBarTheme: base.snackBarTheme.copyWith(
        backgroundColor: const Color(0xFF202124),
        contentTextStyle: base.textTheme.bodyMedium?.copyWith(
          color: Colors.white,
        ),
        actionTextColor: Colors.white,
        behavior: SnackBarBehavior.floating,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dialogTheme: base.dialogTheme.copyWith(
        backgroundColor: base.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: base.bottomSheetTheme.copyWith(
        backgroundColor: base.colorScheme.surface,
        modalBackgroundColor: base.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
      ),
    );
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.themeMode,
      builder: (context, mode, _) => MaterialApp.router(
        title: 'Simple Music',
        debugShowCheckedModeBanner: false,
        theme: glassAwareTheme(AppTheme.light(albumColor)),
        darkTheme: glassAwareTheme(AppTheme.dark(albumColor)),
        themeMode: mode,
        themeAnimationDuration: const Duration(milliseconds: 300),
        themeAnimationCurve: Curves.easeInOutCubic,
        routerConfig: appRouter,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          final accessibleTheme = media.highContrast
              ? Theme.of(context).copyWith(
                  snackBarTheme: Theme.of(context).snackBarTheme.copyWith(
                    backgroundColor: const Color(0xFF202124),
                    contentTextStyle: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: Colors.white),
                    actionTextColor: Colors.white,
                  ),
                  dialogTheme: Theme.of(context).dialogTheme.copyWith(
                    backgroundColor: Theme.of(context).colorScheme.surface,
                  ),
                  bottomSheetTheme: Theme.of(context).bottomSheetTheme.copyWith(
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    modalBackgroundColor: Theme.of(context).colorScheme.surface,
                  ),
                )
              : null;
          // Evita que una escala de texto extrema rompa los layouts sin
          // impedir que el usuario aumente el tamaño de letra.
          return MediaQuery(
            data: media.copyWith(
              textScaler: media.textScaler.clamp(
                minScaleFactor: 1,
                maxScaleFactor: 1.4,
              ),
            ),
            child: Theme(
              data: accessibleTheme ?? Theme.of(context),
              child: HomeWidgetSync(
                child: PermissionOnboarding(
                  child: UpdateCheckHost(
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
