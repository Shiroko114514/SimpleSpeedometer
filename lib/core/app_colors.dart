import 'package:flutter/material.dart';

/// 深色仪表盘配色：低亮度底色 + 青色强调色，减少夜间读数时的眩光。
abstract final class AppColors {
  static const Color bgTop = Color(0xFF0A1017);
  static const Color bgBottom = Color(0xFF14202F);
  static const Color card = Color(0x14FFFFFF);
  static const Color border = Color(0x1FFFFFFF);
  static const Color textPrimary = Color(0xFFECF2FF);
  static const Color textMuted = Color(0xFF8395B0);
  static const Color accent = Color(0xFF31E1C4);
  static const Color track = Color(0x1FFFFFFF);
  static const Color arcLow = Color(0xFF31E1C4);
  static const Color arcMid = Color(0xFFFFC857);
  static const Color arcHigh = Color(0xFFFF5470);
}
