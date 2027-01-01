/// Returns the album ID from a JM number such as `JM123456` or `123456`.
///
/// Spaces and a single separator after the prefix are accepted for pasted
/// numbers. Ordinary numeric queries and partial JM numbers stay normal search.
String? albumIdFromJmNumber(String query) {
  final normalized = query.trim();
  if (RegExp(r'^\d+$').hasMatch(normalized)) return normalized;
  final match = RegExp(
    r'^JM\s*[-#]?\s*(\d+)$',
    caseSensitive: false,
  ).firstMatch(normalized);
  return match?.group(1);
}
