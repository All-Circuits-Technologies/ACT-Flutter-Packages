// SPDX-FileCopyrightText: 2026 Benoit Rolandeau <benoit.rolandeau@allcircuits.com>
//
// SPDX-License-Identifier: LicenseRef-ALLCircuits-ACT-1.1

import 'package:act_splash_screen_manager/act_splash_screen_manager.dart';
import 'package:material_ui/material_ui.dart';

/// Time the example pretends to need to be ready, so that the splash screen can be seen.
const initializationDuration = Duration(seconds: 2);

/// Run the example: build the manager of the splash screen, then display the application.
Future<void> main() async {
  // An application registers the builder in its global manager, which builds and initializes the
  // manager with the others. The example has no global manager, so it asks the builder directly.
  final manager = await const SplashScreenBuilder().asyncFactory();

  runApp(_ExampleApp(manager: manager));
}

/// Application displaying the image of the splash screen until it is ready, then its own view.
class _ExampleApp extends StatefulWidget {
  /// Manager holding the splash screen of the platform.
  final AbsSplashScreenManager manager;

  /// Class constructor
  const _ExampleApp({required this.manager});

  /// Create the state of the example application.
  @override
  State<_ExampleApp> createState() => _ExampleAppState();
}

/// State of the example application, which waits [initializationDuration] before it is ready.
class _ExampleAppState extends State<_ExampleApp> {
  /// Whether the application is ready to show its own view.
  bool _ready;

  /// Class constructor
  _ExampleAppState() : _ready = false;

  /// After the first frame and the initialization duration, initialize the splash screen manager
  /// after the view and show the application.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(initializationDuration);
      if (!mounted) {
        return;
      }

      await widget.manager.initAfterView(context);
      setState(() => _ready = true);
    });
  }

  /// Build the splash screen cover, then the application page once it is ready.
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: "ACT splash screen",
    home: _ready
        ? const Scaffold(body: Center(child: Text("The application is ready")))
        : const SplashScreenCover(image: AssetImage("assets/splash.png")),
  );
}
