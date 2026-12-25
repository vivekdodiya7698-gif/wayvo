import 'package:material_ui/material_ui.dart';
import '../constants/brand_constants.dart';

/// Displays the official WAYVO logo using its exact unmodified asset file.
///
/// Always uses [BoxFit.contain] so the logo is never cropped, stretched,
/// distorted, or recolored. When the official PNG asset has not yet been
/// added to `assets/branding/wayvo_logo.png`, renders a clean typographic
/// WAYVO placeholder (never the legacy TripMitra AI logo).
class WayvoLogo extends StatelessWidget {
  const WayvoLogo({
    super.key,
    this.width,
    this.height,
    this.darkSurface = false,
  });

  final double? width;
  final double? height;

  /// Adjusts fallback placeholder contrast only; never modifies the real logo.
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    final fallbackHeight = height ?? 48;
    final fontSize = (fallbackHeight * 0.44).clamp(16.0, 44.0);

    return Image.asset(
      BrandConstants.logoAssetPath,
      width: width,
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      semanticLabel: '${BrandConstants.appName} logo',
      errorBuilder: (_, _, _) => _WayvoLogoPlaceholder(
        height: fallbackHeight,
        fontSize: fontSize,
        darkSurface: darkSurface,
      ),
    );
  }
}

class _WayvoLogoPlaceholder extends StatelessWidget {
  const _WayvoLogoPlaceholder({
    required this.height,
    required this.fontSize,
    required this.darkSurface,
  });

  final double height;
  final double fontSize;
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    final blue =
        darkSurface ? const Color(0xFF4A9DFF) : const Color(0xFF1668E3);
    final textColor = darkSurface ? Colors.white : const Color(0xFF0E2344);

    return SizedBox(
      height: height,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.navigation_rounded,
              color: blue,
              size: fontSize * 1.05,
            ),
            SizedBox(width: fontSize * 0.22),
            Text(
              BrandConstants.appName,
              style: TextStyle(
                color: textColor,
                fontSize: fontSize,
                fontWeight: FontWeight.w900,
                letterSpacing: fontSize * 0.14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
