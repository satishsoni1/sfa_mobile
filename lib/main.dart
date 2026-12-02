import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'providers/report_provider.dart';
import 'providers/auth_provider.dart';
import 'presentation/dashboard/dashboard_screen.dart';
import 'presentation/login/login_screen.dart';
import 'presentation/webview/internal_webview_screen.dart';
import 'presentation/widgets/offline_popup_overlay.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {}
  debugPrint('[FCM] Background message received: ${message.messageId}');
}

void main() async {
  // Required before any async work in main().
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );
    }
    debugPrint('[Firebase] Initialized successfully.');
  } catch (e) {
    debugPrint('[Firebase] Initialization error (non-fatal): $e');
  }
  
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ReportProvider()),
        // AuthProvider checks existing session on creation.
        ChangeNotifierProvider(
          create: (_) => AuthProvider()..checkLoginStatus(),
        ),
      ],
      child: const ZForceApp(),
    ),
  );
}

class ZForceApp extends StatelessWidget {
  const ZForceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, auth, child) {
        return MaterialApp(
          title: 'vodo-app',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          builder: (context, child) {
            return OfflinePopupOverlay(
              child: child ?? const SizedBox.shrink(),
            );
          },
          onGenerateRoute: (settings) {
            if (settings.name == InternalWebViewScreen.routeName) {
              final args = settings.arguments;
              if (args is InternalWebViewArgs) {
                return MaterialPageRoute(
                  builder: (_) => InternalWebViewScreen(args: args),
                  settings: settings,
                );
              }
            }
            return null;
          },
          // Smart navigation based on Auth State.
          home: auth.isLoading
              ? const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                )
              : auth.isAuthenticated
              ? const DashboardScreen()
              : const LoginScreen(),
        );
      },
    );
  }
}
