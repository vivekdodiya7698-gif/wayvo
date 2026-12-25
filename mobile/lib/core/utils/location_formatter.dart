/// Centralized human-readable location formatter for WAYVO.
/// Strips Google Plus Codes (e.g. `Q5M6+CH2`, `6QX7+ABC`, `7JVWQ5M6+CH2`)
/// and prevents raw GPS coordinates from leaking into user-facing UI labels.
class LocationFormatter {
  LocationFormatter._();

  static final RegExp _plusCodeTokenRegex = RegExp(
    r'^[A-Za-z0-9]{2,8}\+[A-Za-z0-9]{2,4}$',
  );

  static final RegExp _inlinePlusCodeRegex = RegExp(
    r'(?:^|(?<=[\s,(·\-|]))([A-Za-z0-9]{2,8}\+[A-Za-z0-9]{2,4})(?=$|[\s,.)·\-|])',
  );

  static final RegExp _rawCoordRegex = RegExp(
    r'^\s*-?\d{1,3}\.\d{3,}\s*,\s*-?\d{1,3}\.\d{3,}\s*$',
  );

  static final RegExp _digitsOnlyRegex = RegExp(r'^\d+$');

  /// Returns `true` when [token] looks like a Google Plus Code (e.g. `Q5M6+CH2`,
  /// `6QX7+ABC`, `7JVWQ5M6+CH2`). Requires at least one digit to avoid touching
  /// ordinary text phrases with `+`.
  static bool isPlusCodeToken(String token) {
    final trimmed = token.trim();
    if (!trimmed.contains('+')) return false;
    return _plusCodeTokenRegex.hasMatch(trimmed) &&
        RegExp(r'\d').hasMatch(trimmed);
  }

  /// Returns `true` when [value] is just a raw `lat, lng` coordinate pair.
  static bool isRawCoordinateString(String value) {
    return _rawCoordRegex.hasMatch(value.trim());
  }

  /// Removes Google Plus Code tokens and normalizes comma/separator punctuation.
  static String stripPlusCodes(String raw) {
    if (raw.trim().isEmpty) return '';

    var cleaned = raw.replaceAllMapped(_inlinePlusCodeRegex, (m) {
      final token = m.group(1) ?? '';
      return isPlusCodeToken(token) ? '' : m.group(0)!;
    });

    // Split on commas to clean empty fragments and deduplicate adjacent parts.
    final parts = cleaned
        .split(',')
        .map((p) => p.replaceAll(RegExp(r'\s{2,}'), ' ').trim())
        .map((p) => p.replaceAll(RegExp(r'^[\s\-·|,]+|[\s\-·|,]+$'), '').trim())
        .where((p) => p.isNotEmpty && !isPlusCodeToken(p) && !isRawCoordinateString(p))
        .toList();

    final deduped = <String>[];
    final seen = <String>{};
    for (final part in parts) {
      final key = part.toLowerCase();
      if (!seen.contains(key)) {
        seen.add(key);
        deduped.add(part);
      }
    }

    return deduped.join(', ').trim();
  }

  /// Formats any location string cleanly without Plus Codes or raw coordinates.
  static String formatLocationName(
    String? raw, {
    String fallback = 'Current Location',
  }) {
    final input = (raw ?? '').trim();
    if (input.isEmpty) return fallback;
    if (isRawCoordinateString(input)) return fallback;

    final cleaned = stripPlusCodes(input);
    if (cleaned.isEmpty || isRawCoordinateString(cleaned)) {
      return fallback;
    }

    final lower = cleaned.toLowerCase();
    if (lower == 'unnamed road' || lower == 'unnamed street') {
      return fallback;
    }
    return cleaned;
  }

  /// Extracts a concise primary place label (city/locality) free of Plus Codes.
  static String shortLocationLabel(
    String? raw, {
    String fallback = 'Current Location',
  }) {
    final clean = formatLocationName(raw, fallback: fallback);
    if (clean == fallback) return fallback;
    final first = clean.split(',').first.trim();
    return first.isNotEmpty ? first : fallback;
  }

  /// Cleans stored or generated trip titles such as `Q5M6+CH2 to Agra`.
  static String formatTripTitle(
    String? title, {
    String? startNameHint,
    String fallbackStart = 'Current Location',
  }) {
    final rawTitle = (title ?? '').trim();
    if (rawTitle.isEmpty) return 'Planned Trip';

    for (final sep in [' to ', ' → ']) {
      final idx = rawTitle.indexOf(sep);
      if (idx >= 0) {
        final leftRaw = rawTitle.substring(0, idx).trim();
        final rightRaw = rawTitle.substring(idx + sep.length).trim();
        final cleanLeft = formatLocationName(
          leftRaw,
          fallback: startNameHint != null
              ? shortLocationLabel(startNameHint, fallback: fallbackStart)
              : fallbackStart,
        );
        final cleanRight = formatLocationName(rightRaw, fallback: 'Destination');
        return '$cleanLeft$sep$cleanRight';
      }
    }

    final cleaned = stripPlusCodes(rawTitle);
    return cleaned.isNotEmpty ? cleaned : fallbackStart;
  }

  /// Constructs a readable `Area, City, State` or `City, State` label from
  /// native platform placemark components, discarding Plus Codes and junk fields.
  static String buildReadablePlacemark({
    String? name,
    String? subLocality,
    String? thoroughfare,
    String? locality,
    String? subAdministrativeArea,
    String? administrativeArea,
    String fallback = '',
  }) {
    bool isUseful(String? s) {
      if (s == null) return false;
      final t = stripPlusCodes(s);
      if (t.isEmpty) return false;
      final lower = t.toLowerCase();
      if (lower == 'unnamed road' ||
          lower == 'unnamed street' ||
          _digitsOnlyRegex.hasMatch(t) ||
          isPlusCodeToken(t) ||
          isRawCoordinateString(t)) {
        return false;
      }
      return true;
    }

    final cleanCity = isUseful(locality)
        ? stripPlusCodes(locality!)
        : (isUseful(subAdministrativeArea)
            ? stripPlusCodes(subAdministrativeArea!)
            : '');
    final cleanState =
        isUseful(administrativeArea) ? stripPlusCodes(administrativeArea!) : '';
    final cleanArea = isUseful(subLocality)
        ? stripPlusCodes(subLocality!)
        : (isUseful(thoroughfare)
            ? stripPlusCodes(thoroughfare!)
            : (isUseful(name) ? stripPlusCodes(name!) : ''));

    final parts = <String>[];
    final seen = <String>{};
    void addPart(String value) {
      if (value.isEmpty) return;
      final key = value.toLowerCase();
      if (!seen.contains(key)) {
        seen.add(key);
        parts.add(value);
      }
    }

    if (cleanArea.isNotEmpty &&
        cleanArea.toLowerCase() != cleanCity.toLowerCase() &&
        cleanArea.toLowerCase() != cleanState.toLowerCase()) {
      addPart(cleanArea);
    }
    addPart(cleanCity);
    addPart(cleanState);

    return parts.isNotEmpty ? parts.join(', ') : fallback;
  }
}
