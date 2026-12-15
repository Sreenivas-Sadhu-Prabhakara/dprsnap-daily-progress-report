import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/register_repository.dart';
import 'data/register_store.dart';
import 'data/site_capture.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the device will not give the app its own storage, the app still opens
  // and still checks reports - it just cannot keep them, and the home screen
  // says so rather than refusing to start.
  RegisterRepository repository;
  try {
    repository = RegisterRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = RegisterRepository.unavailable();
  }

  runApp(DprsnapApp(store: RegisterStore(repository)));
}

class DprsnapApp extends StatefulWidget {
  const DprsnapApp({required this.store, this.capture, super.key});

  final RegisterStore store;

  /// The camera and position sensor. Tests pass a fake one.
  final SiteCapture? capture;

  @override
  State<DprsnapApp> createState() => _DprsnapAppState();
}

class _DprsnapAppState extends State<DprsnapApp> {
  late final SiteCapture _capture = widget.capture ?? SiteCapture();

  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RegisterScope(
      notifier: widget.store,
      child: CaptureScope(
        capture: _capture,
        child: MaterialApp(
          title: 'DPRsnap',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: const HomeScreen(),
        ),
      ),
    );
  }
}
