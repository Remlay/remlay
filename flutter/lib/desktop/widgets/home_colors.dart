import 'package:flutter/material.dart';

class HomeColors {
  final bool dark;

  HomeColors.of(BuildContext context)
      : dark = Theme.of(context).brightness == Brightness.dark;

  Color get canvas => dark ? const Color(0xFF141416) : const Color(0xFFF2F2F5);
  Color get sidebar => canvas;
  Color get card => dark ? const Color(0xFF202023) : Colors.white;
  Color get field => dark ? const Color(0xFF2D2D31) : const Color(0xFFEDEDF1);
  Color get pill => dark ? const Color(0x12FFFFFF) : const Color(0x0D000000);
  Color get selection =>
      dark ? const Color(0xFF38383D) : const Color(0xFFD6D6DC);
  Color get line => dark ? const Color(0x17FFFFFF) : const Color(0x18000000);
  Color get text => dark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
  Color get muted => dark ? const Color(0xFFACACB5) : const Color(0xFF64646E);
  Color get accent => dark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
  Color get onAccent => dark ? const Color(0xFF09090B) : Colors.white;
  Color get warning => dark ? const Color(0xFFD4D4D8) : const Color(0xFF3F3F46);
  Color get online => const Color(0xFF34D399);
}
