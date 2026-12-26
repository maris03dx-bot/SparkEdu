import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:http/http.dart' as http;

import 'firebase_options.dart';

// ============================================================
// CONFIGURATION
// ============================================================

const String siteKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');

const String apiUrl =
    'https://sparkedu-academic-auth.netlify.app/api/student-login';

// ============================================================
// MAIN
// ============================================================

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: OnlineAuthTest(),
    ),
  );
}

// ============================================================
// ONLINE AUTHENTICATION TEST
// ============================================================

class OnlineAuthTest extends StatefulWidget {
  const OnlineAuthTest({super.key});

  @override
  State<OnlineAuthTest> createState() => _OnlineAuthTestState();
}

class _OnlineAuthTestState extends State<OnlineAuthTest> {
  bool running = false;
  bool initialized = false;
  bool passed = false;

  String status = 'Ready to test online authentication.';

  // ==========================================================
  // DISPLAY TEST OUTPUT
  // ==========================================================

  void log(String message) {
    debugPrint(message);

    if (!mounted) return;

    setState(() {
      status += '\n$message';
    });
  }

  // ==========================================================
  // INITIALIZE FIREBASE
  // ==========================================================

  Future<void> initializeFirebase() async {
    if (initialized) return;

    if (siteKey.isEmpty) {
      throw Exception('Missing reCAPTCHA site key.');
    }

    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }

    if (Firebase.app().options.projectId != 'sparkedu-4c3e9') {
      throw Exception('Incorrect Firebase project.');
    }

    await FirebaseAppCheck.instance.activate(
      providerWeb: ReCaptchaEnterpriseProvider(siteKey),
    );

    initialized = true;

    log('PASS: Academic Firebase initialized');
  }

  // ==========================================================
  // RUN ONLINE SECURITY TEST
  // ==========================================================

  Future<void> runTest() async {
    if (running) return;

    setState(() {
      running = true;
      passed = false;
      status = 'Starting hosted authentication test...';
    });

    try {
      await initializeFirebase();

      log('Requesting App Check token...');

      final token = await FirebaseAppCheck.instance
          .getToken(true)
          .timeout(const Duration(seconds: 30));

      if (token == null || token.isEmpty) {
        throw Exception('App Check token unavailable.');
      }

      log('PASS: App Check token received');

      // Generate a fresh fictional register number.
      // No existing student account is used.

      final String testRegisterNo =
          '900${DateTime.now().microsecondsSinceEpoch}';

      log('');
      log('Sending 6 simultaneous test requests...');

      final responses = await Future.wait(
        List.generate(
          6,
          (_) => http
              .post(
                Uri.parse(apiUrl),
                headers: {
                  'Content-Type': 'application/json',
                  'X-Firebase-AppCheck': token,
                },
                body: jsonEncode({
                  'registerNo': testRegisterNo,
                  'password': 'DummyTestOnly123',
                }),
              )
              .timeout(const Duration(seconds: 45)),
        ),
      );

      int allowed = 0;
      int blocked = 0;

      for (int i = 0; i < responses.length; i++) {
        final response = responses[i];

        log('Request ${i + 1}: HTTP ${response.statusCode}');

        Map<String, dynamic> body;

        try {
          body = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
        } catch (_) {
          log('Unexpected response format.');
          continue;
        }

        final message = body['message']?.toString() ?? '';

        log(message);

        if (response.statusCode == 503 &&
            message == 'Login service not configured.') {
          allowed++;
        }

        if (response.statusCode == 429 &&
            message == 'Too many login attempts. Please try again later.') {
          blocked++;
        }
      }

      log('');
      log('================================');
      log('Allowed requests: $allowed');
      log('Blocked requests: $blocked');
      log('================================');

      if (allowed == 5 && blocked == 1) {
        log('PASS: Hosted App Check verification');
        log('PASS: Hosted database connection');
        log('PASS: Concurrent rate limiting');
        log('ALL TESTS PASSED');

        if (mounted) {
          setState(() {
            passed = true;
          });
        }
      } else {
        log('TEST FAILED: Unexpected results.');
      }
    } catch (error) {
      log('TEST ERROR: ${error.runtimeType}');
      log('Check Firebase App Check and Netlify logs.');
    } finally {
      if (mounted) {
        setState(() {
          running = false;
        });
      }
    }
  }

  // ==========================================================
  // USER INTERFACE
  // ==========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F5FA),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Icon(
                  passed ? Icons.verified_user : Icons.security,
                  size: 90,
                  color: passed ? Colors.green : const Color(0xFF6B4FD3),
                ),

                const SizedBox(height: 16),

                const Text(
                  'SparkEdu',
                  style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold),
                ),

                const Text(
                  'HOSTED STUDENT AUTHENTICATION TEST',
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 30),

                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF6B4FD3),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 16,
                    ),
                  ),
                  onPressed: running ? null : runTest,
                  child: Text(running ? 'TESTING...' : 'RUN TEST'),
                ),

                const SizedBox(height: 30),

                if (running) const CircularProgressIndicator(),

                const SizedBox(height: 16),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: passed ? Colors.green : Colors.black12,
                    ),
                  ),
                  child: SelectableText(
                    status,
                    style: const TextStyle(fontSize: 14, height: 1.6),
                  ),
                ),

                const SizedBox(height: 20),

                const Text(
                  'Student Register Number login only.\n'
                  'No real student credentials are used.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
