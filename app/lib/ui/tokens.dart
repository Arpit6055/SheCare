// Design tokens and shared components: the "warm editorial" system.
//
// Every screen takes colour, type, spacing, shape and motion from here so the
// app reads as one product. Palette: paper, clay, sage and aubergine. Clay is
// reserved for recorded bleeding and the one primary action on a screen;
// estimates are always softer (tints, dashes), never solid clay. No pink wash.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Brand palette. Contrast ratios are against [ivory] (light) or [night]
/// (dark) and were checked with the WCAG formula.
class Palette {
  // Light.
  static const ivory = Color(0xFFFBF6EF); // canvas
  static const paper = Color(0xFFF3EBE1); // sunk surface, chips
  static const card = Color(0xFFFFFCF8); // raised card
  static const ink = Color(0xFF2A1F24); // 14.9:1
  static const inkSoft = Color(0xFF5E5157); // 7.0:1
  static const line = Color(0xFFE4D8CC);

  /// Recorded period. Solid fill. White text on it is 5.6:1.
  static const period = Color(0xFFA14E3B); // 5.2:1 on ivory
  static const periodSoft = Color(0xFFF2DBD2);

  /// Estimated period window. Dashed ring / soft hatch, never solid.
  static const predicted = Color(0xFFB0634D); // 4.1:1, graphics only

  /// Estimated fertile window: sage tint. Estimated ovulation: sage ring.
  static const fertile = Color(0xFF4F6C50); // 5.6:1
  static const fertileSoft = Color(0xFFDDE7D8);

  /// Aubergine: privacy, lock and night accents.
  static const plum = Color(0xFF4E3049);
  static const plumSoft = Color(0xFFEADDE6);

  // Atmosphere glows (decorative only, never behind small text alone).
  static const apricot = Color(0xFFF4D5C2);
  static const sageMist = Color(0xFFDCE7D6);
  static const sand = Color(0xFFF1E4D3);

  // Dark.
  static const night = Color(0xFF161216);
  static const nightCard = Color(0xFF231C22);
  static const nightRaised = Color(0xFF2B2329);
  static const nightInk = Color(0xFFF4ECE7); // 16:1
  static const nightInkSoft = Color(0xFFC9BDB9); // 10:1
  static const nightLine = Color(0xFF3B3239);
  static const periodNight = Color(0xFFE8937D); // 7.6:1
  static const periodSoftNight = Color(0xFF4A2A25);
  static const predictedNight = Color(0xFFD9826C);
  static const fertileNight = Color(0xFFA2C29C); // 10:1
  static const fertileSoftNight = Color(0xFF243127);
  static const plumNight = Color(0xFFD7B4CF);
  static const plumSoftNight = Color(0xFF3A2636);
  static const glowPlum = Color(0xFF3B2335);
  static const glowSage = Color(0xFF1C2A22);
  static const glowClay = Color(0xFF3A2220);
}

/// 4-point spacing scale.
class Space {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, xxl = 32.0, xxxl = 48.0;
}

/// Expressive, soft geometry: big cards, pill chips, round keys.
class Radii {
  static const xs = 8.0, sm = 12.0, md = 18.0, lg = 28.0, xl = 36.0, pill = 999.0;
}

/// Motion tokens. Everything collapses to zero when the system asks for
/// reduced motion.
class Motion {
  static const short = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 280);
  static const long = Duration(milliseconds: 460);
  static const enter = Curves.easeOutCubic;
  static const spring = Curves.easeOutBack;
  static bool reduced(BuildContext c) => MediaQuery.maybeDisableAnimationsOf(c) ?? false;
  static Duration of(BuildContext c, Duration d) => reduced(c) ? Duration.zero : d;
}

/// Colours that depend on brightness, read through `context.tone`.
class Tone {
  final Brightness brightness;
  const Tone(this.brightness);
  bool get dark => brightness == Brightness.dark;
  Color get bg => dark ? Palette.night : Palette.ivory;
  Color get card => dark ? Palette.nightCard : Palette.card;
  Color get raised => dark ? Palette.nightRaised : Palette.paper;
  Color get ink => dark ? Palette.nightInk : Palette.ink;
  Color get inkSoft => dark ? Palette.nightInkSoft : Palette.inkSoft;
  Color get line => dark ? Palette.nightLine : Palette.line;
  Color get period => dark ? Palette.periodNight : Palette.period;
  Color get onPeriod => dark ? Palette.night : Colors.white;
  Color get periodSoft => dark ? Palette.periodSoftNight : Palette.periodSoft;
  Color get predicted => dark ? Palette.predictedNight : Palette.predicted;
  Color get fertile => dark ? Palette.fertileNight : Palette.fertile;
  Color get fertileSoft => dark ? Palette.fertileSoftNight : Palette.fertileSoft;
  Color get plum => dark ? Palette.plumNight : Palette.plum;
  Color get plumSoft => dark ? Palette.plumSoftNight : Palette.plumSoft;
  List<Color> get glows => dark
      ? const [Palette.glowPlum, Palette.glowSage, Palette.glowClay]
      : const [Palette.apricot, Palette.sageMist, Palette.sand];
  List<BoxShadow> get shadow => dark
      ? const []
      : [BoxShadow(color: const Color(0xFF7A4A3A).withValues(alpha: .07), blurRadius: 24, offset: const Offset(0, 8))];
}

extension ToneX on BuildContext {
  Tone get tone => Tone(Theme.of(this).brightness);
  TextTheme get type => Theme.of(this).textTheme;
}

const serif = 'serif'; // Noto Serif on Android.
const sans = 'Roboto';

ThemeData buildTheme(Brightness b) {
  final t = Tone(b);
  final scheme = ColorScheme.fromSeed(seedColor: Palette.period, brightness: b).copyWith(
    primary: t.period,
    onPrimary: t.onPeriod,
    primaryContainer: t.periodSoft,
    onPrimaryContainer: t.ink,
    secondary: t.fertile,
    secondaryContainer: t.fertileSoft,
    onSecondaryContainer: t.ink,
    tertiary: t.plum,
    surface: t.bg,
    onSurface: t.ink,
    onSurfaceVariant: t.inkSoft,
    outline: t.line,
    outlineVariant: t.line,
    surfaceContainerLowest: t.card,
    surfaceContainerLow: t.card,
    surfaceContainer: t.raised,
    surfaceContainerHigh: t.raised,
    surfaceContainerHighest: t.raised,
    error: b == Brightness.light ? const Color(0xFFA3302A) : const Color(0xFFFFB4A8),
  );
  TextStyle s(double size, {FontWeight w = FontWeight.w400, double? h, Color? c, String f = sans, double ls = 0}) =>
      TextStyle(fontFamily: f, fontSize: size, fontWeight: w, height: h, color: c ?? t.ink, letterSpacing: ls);
  final text = TextTheme(
    displayLarge: s(76, h: 1.0, f: serif, ls: -2.5),
    displayMedium: s(46, h: 1.05, f: serif, ls: -1),
    displaySmall: s(36, h: 1.1, f: serif, ls: -.5),
    headlineLarge: s(31, h: 1.15, f: serif, ls: -.4),
    headlineMedium: s(24, h: 1.2, f: serif, ls: -.2),
    headlineSmall: s(20, h: 1.25, f: serif),
    titleLarge: s(20, w: FontWeight.w600, h: 1.25),
    titleMedium: s(16, w: FontWeight.w600, h: 1.3),
    titleSmall: s(14, w: FontWeight.w600, h: 1.3),
    bodyLarge: s(16, h: 1.45),
    bodyMedium: s(15, h: 1.45),
    bodySmall: s(13, h: 1.4, c: t.inkSoft),
    labelLarge: s(16, w: FontWeight.w600),
    labelMedium: s(12.5, w: FontWeight.w700, c: t.inkSoft, ls: 1.1),
    labelSmall: s(12, w: FontWeight.w600, c: t.inkSoft, ls: .3),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.pill));
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    fontFamily: sans,
    scaffoldBackgroundColor: t.bg,
    canvasColor: t.bg,
    textTheme: text,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: t.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        padding: const EdgeInsets.symmetric(horizontal: Space.xl, vertical: Space.md),
        shape: shape,
        textStyle: text.labelLarge,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: Space.xl, vertical: Space.md),
        shape: shape,
        foregroundColor: t.ink,
        backgroundColor: t.card.withValues(alpha: t.dark ? .5 : .7),
        side: BorderSide(color: t.line, width: 1.5),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: t.period,
        shape: shape,
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(48, 48))),
    chipTheme: ChipThemeData(
      backgroundColor: t.card,
      selectedColor: t.periodSoft,
      side: BorderSide(color: t.line, width: 1.2),
      labelStyle: TextStyle(fontFamily: sans, fontSize: 15, color: t.ink),
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.pill)),
      showCheckmark: true,
      checkmarkColor: t.ink,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.raised,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Radii.md), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        borderSide: BorderSide(color: t.period, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: t.card.withValues(alpha: .92),
      surfaceTintColor: Colors.transparent,
      indicatorColor: t.periodSoft,
      indicatorShape: const StadiumBorder(),
      height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: sans,
          fontSize: 12.5,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w600,
          color: s.contains(WidgetState.selected) ? t.ink : t.inkSoft,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? t.ink : t.inkSoft)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: t.bg,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: t.line,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: t.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      titleTextStyle: text.headlineSmall,
      contentTextStyle: text.bodyMedium,
    ),
    switchTheme: SwitchThemeData(
      // Off switches need a visible thumb and outline on cream paper (3:1
      // non-text contrast), not the pale hairline colour.
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.onPeriod : t.inkSoft),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.period : t.card),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : t.inkSoft),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: t.periodSoft,
        selectedForegroundColor: t.ink,
        foregroundColor: t.ink,
        side: BorderSide(color: t.line, width: 1.2),
        textStyle: text.labelLarge?.copyWith(fontSize: 15),
      ),
    ),
    dividerTheme: DividerThemeData(color: t.line, space: 1, thickness: 1),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.lg),
      minVerticalPadding: Space.md,
      iconColor: t.inkSoft,
      titleTextStyle: text.bodyLarge,
      subtitleTextStyle: text.bodySmall,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: t.ink,
      actionTextColor: t.dark ? Palette.period : Palette.periodNight,
      contentTextStyle: TextStyle(fontFamily: sans, color: t.bg, fontSize: 15),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: t.period, linearTrackColor: t.raised),
  );
}

/// The atmospheric backdrop behind every screen: a paper (or night) canvas
/// with large, very soft colour glows and two faint contour lines. Painted
/// once and cached; it never sits under small text at full strength.
enum Mood { calm, bloom, night }

class Atmosphere extends StatelessWidget {
  final Widget child;
  final Mood mood;
  const Atmosphere({super.key, required this.child, this.mood = Mood.calm});
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: IgnorePointer(child: CustomPaint(painter: _AtmospherePainter(context.tone, mood))),
        ),
      ),
      child,
    ],
  );
}

class _AtmospherePainter extends CustomPainter {
  final Tone t;
  final Mood mood;
  _AtmospherePainter(this.t, this.mood);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final night = mood == Mood.night;
    final base = night ? (t.dark ? const Color(0xFF130E13) : const Color(0xFF2B1B28)) : t.bg;
    canvas.drawRect(rect, Paint()..color = base);
    final g = t.glows;
    final strength = switch (mood) { Mood.calm => .75, Mood.bloom => 1.0, Mood.night => 1.0 };
    void glow(Offset c, double r, Color color, double a) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(c, r, [color.withValues(alpha: a * strength), color.withValues(alpha: 0)]),
      );
    }

    final w = size.width, h = size.height;
    if (night) {
      glow(Offset(w * .85, h * .08), w * .9, const Color(0xFF6B3A5E), .55);
      glow(Offset(w * .05, h * .55), w * .8, const Color(0xFF2E4A3C), .40);
      glow(Offset(w * .6, h * 1.05), w * .9, const Color(0xFF7A3B30), .35);
    } else {
      glow(Offset(w * .92, -h * .02), w * .95, g[0], t.dark ? .9 : .85);
      glow(Offset(-w * .1, h * .32), w * .75, g[1], t.dark ? .8 : .7);
      glow(Offset(w * .7, h * .62), w * .6, g[2], t.dark ? .5 : .55);
    }
    // Two faint contour lines, like an editorial print.
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = (night ? Colors.white : t.ink).withValues(alpha: night ? .06 : (t.dark ? .05 : .045));
    for (var i = 0; i < 2; i++) {
      final p = Path()..moveTo(-20, h * (.18 + i * .05));
      p.cubicTo(w * .3, h * (.08 + i * .05), w * .65, h * (.30 + i * .04), w + 20, h * (.14 + i * .06));
      canvas.drawPath(p, line);
    }
  }

  @override
  bool shouldRepaint(_AtmospherePainter old) => old.t.brightness != t.brightness || old.mood != mood;
}

/// A raised card: warm paper, hairline edge, soft shadow in light mode.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final String? semanticLabel;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(Space.xl), this.onTap, this.color, this.semanticLabel});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final r = BorderRadius.circular(Radii.lg);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: r, boxShadow: t.shadow),
      child: Material(
        color: color ?? t.card,
        shape: RoundedRectangleBorder(borderRadius: r, side: BorderSide(color: t.line.withValues(alpha: .7))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Small uppercase section label (an editorial "eyebrow").
class SectionLabel extends StatelessWidget {
  final String text;
  final EdgeInsetsGeometry padding;
  const SectionLabel(this.text, {super.key, this.padding = const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, Space.sm)});
  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Semantics(header: true, child: Text(text.toUpperCase(), style: context.type.labelMedium)),
  );
}

/// "Estimate" pill used wherever a value is calculated rather than recorded.
class EstimateTag extends StatelessWidget {
  final String label;
  final IconData? icon;
  const EstimateTag({super.key, this.label = 'Estimate', this.icon});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Space.sm + 2, vertical: 3),
    decoration: BoxDecoration(
      color: context.tone.raised.withValues(alpha: .7),
      border: Border.all(color: context.tone.inkSoft.withValues(alpha: .35)),
      borderRadius: BorderRadius.circular(Radii.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 14, color: context.tone.inkSoft), const SizedBox(width: Space.xs)],
        Flexible(child: Text(label, style: context.type.bodySmall?.copyWith(fontSize: 12.5))),
      ],
    ),
  );
}

/// Empty / informational state with an optional illustration and action.
class Hint extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final String? action;
  final VoidCallback? onAction;
  final Widget? art;
  const Hint({super.key, required this.icon, required this.title, required this.body, this.action, this.onAction, this.art});
  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (art != null) Center(child: art) else Icon(icon, color: context.tone.inkSoft),
        const SizedBox(height: Space.md),
        Text(title, style: context.type.headlineSmall),
        const SizedBox(height: Space.xs),
        Text(body, style: context.type.bodyMedium?.copyWith(color: context.tone.inkSoft)),
        if (action != null) ...[
          const SizedBox(height: Space.md),
          FilledButton.tonal(onPressed: onAction, child: Text(action!)),
        ],
      ],
    ),
  );
}

/// Round icon badge used in lists and cards.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color? color, background;
  final double size;
  const IconBadge(this.icon, {super.key, this.color, this.background, this.size = 40});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: background ?? context.tone.raised, shape: BoxShape.circle),
    child: Icon(icon, size: size * .5, color: color ?? context.tone.ink),
  );
}

void toast(BuildContext context, String message, {String? undo, VoidCallback? onUndo}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        // Undo stays available for a few seconds, then gets out of the way.
        persist: false,
        duration: const Duration(seconds: 6),
        action: undo == null ? null : SnackBarAction(label: undo, onPressed: onUndo ?? () {}),
      ),
    );
}
