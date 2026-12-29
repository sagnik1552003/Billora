import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/data/auth_repository.dart';
import '../features/auth/presentation/auth_screen.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class BilloraApp extends ConsumerWidget {
  const BilloraApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final needsSignIn = ref.watch(authRepositoryProvider) != null &&
        ref.watch(currentUserProvider) == null;
    if (needsSignIn) {
      // The router isn't even created, so no screen is reachable signed out.
      return MaterialApp(
        title: 'Billora',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        home: const AuthScreen(),
      );
    }
    return MaterialApp.router(
      title: 'Billora',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      // Follows the OS. Glass and colour tokens are defined for both modes.
      themeMode: ThemeMode.system,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
