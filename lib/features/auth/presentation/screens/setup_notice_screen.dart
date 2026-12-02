import 'package:material_ui/material_ui.dart';

/// Shown when Firebase has not been configured yet (see
/// [FirebaseConfig.isConfigured]). The app cannot reach any real data in
/// this state, so instead of crashing it explains exactly what to do.
class SetupNoticeScreen extends StatelessWidget {
  const SetupNoticeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Setup needed')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.cloud_off_outlined,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Firebase is not connected yet',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              const Text(
                'This build ships without a real Firebase project so it can '
                'be compiled and checked anywhere. Chirkut needs its OWN '
                'project (not the Meal Manager one). To finish the one-time '
                'setup:',
              ),
              const SizedBox(height: 16),
              const _Step(
                number: 1,
                text: 'Create a free Firebase project at '
                    'console.firebase.google.com',
              ),
              const _Step(
                number: 2,
                text: 'Register the Android app with package name '
                    'com.chirkut.chirkut and download google-services.json '
                    'into android/app/',
              ),
              const _Step(
                number: 3,
                text: 'In the project folder run: dart pub global activate '
                    'flutterfire_cli, then flutterfire configure',
              ),
              const _Step(
                number: 4,
                text: 'Set FirebaseConfig.isConfigured = true in '
                    'lib/core/config/firebase_config.dart',
              ),
              const _Step(
                number: 5,
                text: 'Enable Email/Password sign-in, create the Cloud '
                    'Firestore database, and paste the security rules from '
                    'the README (media uploads use Cloudinary — no '
                    'Firebase Storage needed)',
              ),
              const SizedBox(height: 16),
              Text(
                'Full step-by-step instructions are in README.md → '
                '"Firebase setup".',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int number;
  final String text;

  const _Step({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            child: Text('$number', style: const TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
