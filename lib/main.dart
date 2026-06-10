import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/library_screen.dart';
import 'services/app_settings.dart';
import 'services/face_gesture_service.dart';
import 'services/library_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GuitarHandsApp());
}

class GuitarHandsApp extends StatelessWidget {
  const GuitarHandsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LibraryService()..load()),
        ChangeNotifierProvider(create: (_) => AppSettings()..load()),
        ChangeNotifierProvider(create: (_) => FaceGestureService()),
      ],
      child: MaterialApp(
        title: 'GuitarHands',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.amber,
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: const LibraryScreen(),
      ),
    );
  }
}
