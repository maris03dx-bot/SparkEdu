import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'screens/splash/splash_screen.dart';

// Public reCAPTCHA Enterprise site key.
// Pass through --dart-define for Web builds.
const String webSiteKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Existing SparkEdu Academic Firebase project.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Initialize App Check.
  if (kIsWeb) {
    if (webSiteKey.isNotEmpty) {
      await FirebaseAppCheck.instance.activate(
        providerWeb: ReCaptchaEnterpriseProvider(webSiteKey),
      );
    } else {
      debugPrint('Web App Check not activated: no site key supplied.');
    }
  } else if (defaultTargetPlatform == TargetPlatform.android) {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
  }

  if (kIsWeb && webSiteKey.isNotEmpty) {
    try {
      final token = await FirebaseAppCheck.instance.getToken();

      debugPrint(
        token != null && token.isNotEmpty
            ? 'SparkEdu App Check: TOKEN RECEIVED'
            : 'SparkEdu App Check: NO TOKEN',
      );
    } catch (e) {
      debugPrint('SparkEdu App Check error: $e');
    }
  }

  runApp(const SparkEduApp());
}

class SparkEduApp extends StatelessWidget {
  const SparkEduApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SparkEdu',
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
      home: const SplashScreen(),
    );
  }
}
