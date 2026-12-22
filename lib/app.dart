import 'package:material_ui/material_ui.dart';

import 'core/app_colors.dart';
import 'pages/speedometer_page.dart';

class SpeedometerApp extends StatelessWidget {
  const SpeedometerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: AppColors.accent,
            brightness: Brightness.dark,
          ).copyWith(
            primary: AppColors.accent,
            onPrimary: const Color(0xFF04211D),
            surface: AppColors.bgBottom,
          ),
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SimpleSpeedometer',
      theme: base.copyWith(
        scaffoldBackgroundColor: AppColors.bgTop,
        appBarTheme: const AppBarThemeData(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        textTheme: base.textTheme.apply(
          bodyColor: AppColors.textPrimary,
          displayColor: AppColors.textPrimary,
        ),
      ),
      home: const SpeedometerPage(),
    );
  }
}
