import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/router/app_router.dart';
import 'core/services/firebase_service.dart';
import 'core/theme/usrexo_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FirebaseService.init();
  runApp(const ProviderScope(child: UsrexoApp()));
}

class UsrexoApp extends ConsumerWidget {
  const UsrexoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'Usrexo',
      debugShowCheckedModeBanner: false,
      theme: UsrexoTheme.light(),
      routerConfig: router,
    );
  }
}
