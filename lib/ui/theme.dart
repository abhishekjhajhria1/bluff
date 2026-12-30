import 'package:material_ui/material_ui.dart';

/// Colours of old matchbox labels: a few flat inks on cream paper.
abstract final class Tint {
  static const ink = Color(0xFF1D1433);
  static const vermilion = Color(0xFFE2341D);
  static const vermilionDeep = Color(0xFFBE2413);
  static const marigold = Color(0xFFFFB71F);
  static const marigoldDeep = Color(0xFFE89500);
  static const paper = Color(0xFFFFF0CC);
  static const paperDim = Color(0xFFF0DCAE);
  static const peacock = Color(0xFF0B5F66);
  static const peacockDeep = Color(0xFF07424A);
  static const leaf = Color(0xFF2C9A57);
  static const ice = Color(0xFFA6E3F2);
  static const rose = Color(0xFFF58CA5);
}

/// Shrikhand for anything shouted, Khand for labels and buttons, Hind for
/// sentences.
abstract final class Lettering {
  static TextStyle shout(double size, [Color color = Tint.paper]) => TextStyle(
    fontFamily: 'Shrikhand',
    fontSize: size,
    height: 1.05,
    color: color,
  );

  static TextStyle label(
    double size, [
    Color color = Tint.paper,
    FontWeight weight = FontWeight.w600,
  ]) => TextStyle(
    fontFamily: 'Khand',
    fontSize: size,
    height: 1.1,
    fontWeight: weight,
    color: color,
  );

  static TextStyle body(double size, [Color color = Tint.paper]) =>
      TextStyle(fontFamily: 'Hind', fontSize: size, height: 1.35, color: color);
}

ThemeData bluffTheme() => ThemeData(
  useMaterial3: true,
  fontFamily: 'Hind',
  scaffoldBackgroundColor: Tint.peacock,
  colorScheme: ColorScheme.fromSeed(
    seedColor: Tint.vermilion,
    primary: Tint.vermilion,
    surface: Tint.paper,
    onSurface: Tint.ink,
  ),
  splashFactory: InkRipple.splashFactory,
);
