import 'package:material_ui/material_ui.dart';

import '../app_settings.dart';

/// Warm stop-motion claymation color palette for Ali Access Max.
/// Light mode = Model 3 (Sunset Clay Diorama).
/// Dark mode  = Model 2 (Dark Espresso & Amber Clay).
abstract final class ClayColors {
  // Light (Model 3 — Sunset Clay Diorama)
  static const lightTop = Color(0xFFF2BE8C);
  static const lightBottom = Color(0xFFF6ECDC);
  static const lightSurface = Color(0xFFFBF4E7);
  static const lightCard = Color(0xFFF9EFE0);
  static const lightAccent = Color(0xFFD66A35);
  static const lightAmber = Color(0xFFE8A045);
  static const lightText = Color(0xFF3D2418);
  static const lightMuted = Color(0xFF7D5B47);
  static const lightShadowDark = Color(0x386E3E22);
  static const lightShadowLight = Color(0xCCFFFDF9);

  // Dark (Model 2 — Roasted Espresso & Honey Amber)
  static const darkTop = Color(0xFF2B1E18);
  static const darkBottom = Color(0xFF1A120E);
  static const darkSurface = Color(0xFF3A2920);
  static const darkCard = Color(0xFF3E2C23);
  static const darkAccent = Color(0xFFF2A84B);
  static const darkTerracotta = Color(0xFFD96E38);
  static const darkText = Color(0xFFF8EFE6);
  static const darkMuted = Color(0xFFCBB59F);
  static const darkShadowDark = Color(0x990C0705);
  static const darkShadowLight = Color(0x24FFDFB8);
}

/// Sculpted 3D clay card decoration with soft outer shadow and bevel rim.
BoxDecoration clayCardDecoration({
  required bool dark,
  double radius = 22,
  Color? color,
  Color? borderColor,
}) {
  return BoxDecoration(
    color: color ?? (dark ? ClayColors.darkCard : ClayColors.lightCard),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: borderColor ??
          (dark
              ? const Color(0x33F2A84B)
              : const Color(0x38C87A4B)),
      width: 1.5,
    ),
    boxShadow: [
      BoxShadow(
        color: dark ? ClayColors.darkShadowDark : ClayColors.lightShadowDark,
        offset: const Offset(0, 8),
        blurRadius: 16,
        spreadRadius: -2,
      ),
      BoxShadow(
        color: dark ? ClayColors.darkShadowLight : ClayColors.lightShadowLight,
        offset: const Offset(-2, -2),
        blurRadius: 6,
      ),
    ],
  );
}

/// Hero claymation couple artwork for Ali Access Max.
/// Automatically switches between Model 3 (Sunset Diorama in Light Mode)
/// and Model 2 (Warm Lantern Window in Dark Mode).
class ClayCoupleHero extends StatelessWidget {
  const ClayCoupleHero({
    super.key,
    required this.dark,
    required this.connected,
    required this.connecting,
    required this.accent,
    this.compact = false,
  });

  final bool dark;
  final bool connected;
  final bool connecting;
  final Color accent;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final height = compact ? 150.0 : 196.0;
    final asset = dark
        ? 'assets/clay_portrait_dark.jpg'
        : 'assets/clay_diorama_light.jpg';
    final glowAlpha = connected ? 0.55 : (connecting ? 0.35 : 0.16);
    final frameColor = dark
        ? const Color(0xFF5D3A28)
        : const Color(0xFFD6824C);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 360),
          curve: Curves.easeOutCubic,
          height: height,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(dark ? 28 : 32),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? const [Color(0xFF6B4430), Color(0xFF3E261B)]
                  : const [Color(0xFFE79D66), Color(0xFFC26A39)],
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: glowAlpha),
                blurRadius: connected ? 26 : 14,
                spreadRadius: connected ? 2 : 0,
              ),
              BoxShadow(
                color: dark
                    ? ClayColors.darkShadowDark
                    : ClayColors.lightShadowDark,
                offset: const Offset(0, 10),
                blurRadius: 18,
                spreadRadius: -4,
              ),
            ],
            border: Border.all(
              color: connected
                  ? accent.withValues(alpha: 0.75)
                  : frameColor.withValues(alpha: 0.8),
              width: 1.8,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(dark ? 22 : 26),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  asset,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.25),
                  filterQuality: FilterQuality.medium,
                ),
                // Soft warm inner vignette for sculpted depth
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.transparent,
                        (dark ? ClayColors.darkBottom : ClayColors.lightBottom)
                            .withValues(alpha: dark ? 0.42 : 0.25),
                      ],
                      stops: const [0.0, 0.65, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Quick one-tap sculpted clay theme toggle (Model 3 Light <-> Model 2 Dark).
class ClayThemeToggle extends StatelessWidget {
  const ClayThemeToggle({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: dark ? 'Sunset Clay (Light)' : 'Espresso Clay (Dark)',
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => settings.update(
          themeMode: dark ? ThemeMode.light : ThemeMode.dark,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: clayCardDecoration(dark: dark, radius: 20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                dark ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded,
                size: 16,
                color: dark ? ClayColors.darkAccent : ClayColors.lightAccent,
              ),
              const SizedBox(width: 5),
              Text(
                dark ? 'Sunset' : 'Espresso',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: dark ? ClayColors.darkText : ClayColors.lightText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
