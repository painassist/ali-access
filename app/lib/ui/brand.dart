import 'package:material_ui/material_ui.dart';

/// Ali Access's look: deep black with metallic gold, after the shield logo.
abstract final class Brand {
  /// The page behind everything.
  static const black = Color(0xFF0B0B0B);

  /// Cards and sheets.
  static const card = Color(0xFF141414);

  /// Raised parts on a card: fields, chips.
  static const raised = Color(0xFF1C1B18);

  static const goldLight = Color(0xFFF7E08A);
  static const gold = Color(0xFFD4A537);
  static const goldDark = Color(0xFF8A6417);

  /// Text on black, a warm white.
  static const text = Color(0xFFF5EFE0);

  /// Quieter text.
  static const muted = Color(0xFFA79E88);

  static const error = Color(0xFFFF5C6C);
  static const busy = Color(0xFFF0B03C);

  /// The gold hairline of cards and dividers.
  static Color get line => gold.withValues(alpha: 0.22);

  /// The metallic gold: light at the top left, deep at the bottom right.
  static const goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [goldLight, gold, goldDark],
    stops: [0, 0.55, 1],
  );

  /// Text or an icon in the gold gradient.
  static Widget goldShader(Widget child) => ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (bounds) => goldGradient.createShader(bounds),
    child: child,
  );

  /// The app's theme, always dark: black and gold.
  static ThemeData theme(String? fontFamily) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: gold,
          brightness: Brightness.dark,
        ).copyWith(
          primary: gold,
          onPrimary: black,
          primaryContainer: const Color(0xFF3A2D0C),
          onPrimaryContainer: goldLight,
          secondary: goldLight,
          onSecondary: black,
          secondaryContainer: gold.withValues(alpha: 0.18),
          onSecondaryContainer: goldLight,
          tertiary: const Color(0xFFE9C46A),
          surface: black,
          onSurface: text,
          onSurfaceVariant: muted,
          surfaceContainerLowest: black,
          surfaceContainerLow: const Color(0xFF111111),
          surfaceContainer: card,
          surfaceContainerHigh: raised,
          surfaceContainerHighest: const Color(0xFF24221D),
          outline: gold.withValues(alpha: 0.45),
          outlineVariant: gold.withValues(alpha: 0.18),
          error: error,
          surfaceTint: Colors.transparent,
        );
    final base = ThemeData(
      colorScheme: scheme,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: black,
      canvasColor: black,
      dividerColor: line,
    );
    final round = BorderRadius.circular(18);
    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: black,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          color: goldLight,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
        iconTheme: const IconThemeData(color: gold),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: round,
          side: BorderSide(color: line),
        ),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 0.8, space: 1),
      listTileTheme: const ListTileThemeData(iconColor: gold, textColor: text),
      iconTheme: const IconThemeData(color: gold),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0E0E0E),
        surfaceTintColor: Colors.transparent,
        indicatorColor: gold.withValues(alpha: 0.20),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? goldLight : muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => base.textTheme.labelMedium?.copyWith(
            color: states.contains(WidgetState.selected) ? goldLight : muted,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: const Color(0xFF0E0E0E),
        indicatorColor: gold.withValues(alpha: 0.20),
        selectedIconTheme: const IconThemeData(size: 24, color: goldLight),
        unselectedIconTheme: const IconThemeData(size: 24, color: muted),
        selectedLabelTextStyle: base.textTheme.labelLarge!.copyWith(
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
          color: goldLight,
        ),
        unselectedLabelTextStyle: base.textTheme.labelLarge!.copyWith(
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          color: muted,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: gold,
          foregroundColor: black,
          shape: RoundedRectangleBorder(borderRadius: round),
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: goldLight,
          side: BorderSide(color: gold.withValues(alpha: 0.6)),
          shape: RoundedRectangleBorder(borderRadius: round),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: goldLight),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: gold,
        foregroundColor: black,
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: raised,
        selectedColor: gold.withValues(alpha: 0.25),
        side: BorderSide(color: line),
        labelStyle: base.textTheme.labelLarge?.copyWith(color: text),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? black : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? gold
              : const Color(0xFF2A2822),
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? gold : line,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? gold : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(black),
        side: BorderSide(color: gold.withValues(alpha: 0.6), width: 1.5),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? gold : muted,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: gold),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: raised,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: gold, width: 1.4),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: line),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          side: BorderSide(color: line),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: line),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: raised,
        contentTextStyle: base.textTheme.bodyMedium?.copyWith(color: text),
        actionTextColor: goldLight,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: line),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? gold.withValues(alpha: 0.22)
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? goldLight : muted,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: line)),
        ),
      ),
    );
  }
}

/// A black card with a gold hairline and a faint gold glow.
class GoldCard extends StatelessWidget {
  const GoldCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.highlighted = false,
    this.radius = 18,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  /// Chosen: a brighter edge and glow.
  final bool highlighted;
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [
        BoxShadow(
          color: Brand.gold.withValues(alpha: highlighted ? 0.22 : 0.06),
          blurRadius: highlighted ? 22 : 14,
          spreadRadius: highlighted ? 1 : 0,
        ),
      ],
    ),
    child: Material(
      color: Brand.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(
          color: highlighted ? Brand.gold.withValues(alpha: 0.85) : Brand.line,
          width: highlighted ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// A thin gold rule that fades out at both ends.
class GoldDivider extends StatelessWidget {
  const GoldDivider({super.key, this.height = 24});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Center(
      child: Container(
        height: 1,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Brand.gold.withValues(alpha: 0),
              Brand.gold.withValues(alpha: 0.55),
              Brand.gold.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    ),
  );
}
