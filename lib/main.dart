import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/firebase_config.dart';
import 'core/providers/core_providers.dart';
import 'core/router/app_router.dart';
import 'core/services/push_service.dart';
import 'core/theme/app_theme.dart';
import 'features/calls/presentation/widgets/incoming_call_listener.dart';
import 'features/notifications/presentation/widgets/push_initializer.dart';
import 'features/users/presentation/widgets/presence_observer.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase is only initialized once a real project has been configured
  // (flutterfire configure + FirebaseConfig.isConfigured = true, see
  // README). Any failure here is NOT fatal: the app opens on a setup
  // notice screen explaining the remaining steps.
  var firebaseReady = false;
  if (FirebaseConfig.isConfigured) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      // Background push delivery (notification messages display
      // automatically; the handler readies Firebase in that isolate).
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      firebaseReady = true;
    } catch (_) {
      firebaseReady = false;
    }
  }

  runApp(
    ProviderScope(
      overrides: [firebaseReadyProvider.overrideWithValue(firebaseReady)],
      child: const ChirkutApp(),
    ),
  );
}

class ChirkutApp extends ConsumerWidget {
  const ChirkutApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Chirkut',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
      // App-wide wrappers: presence tracking, push registration and the
      // incoming-call prompt sit above every screen.
      builder: (context, child) {
        return PresenceObserver(
          child: PushInitializer(
            child: IncomingCallListener(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },
    );
  }
}
