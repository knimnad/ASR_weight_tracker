String normalizeText(String s) {
  return s
      .toLowerCase()
      .replaceAll(RegExp(r'[\n\r\t]+'), ' ')
      .replaceAll(RegExp(r'[^a-z0-9\s\.]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
