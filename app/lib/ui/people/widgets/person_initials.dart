/// The first letters of up to two words of [name].
String personInitials(String name) {
  final initials = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .take(2)
      .map((s) => String.fromCharCode(s.runes.first))
      .join()
      .toUpperCase();
  return initials.isEmpty ? '?' : initials;
}
