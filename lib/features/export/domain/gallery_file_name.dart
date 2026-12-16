/// The gallery file name of an export (m2-design §3.5):
/// `<project name>-<yyyyMMdd-HHmmss>.jpg`, in local time, with the name
/// cleaned by [safeFileStem] so the whole stays well under the usual
/// 255-byte limit.
String galleryFileName(String projectName, DateTime time) {
  final name = safeFileStem(projectName);
  String two(int n) => n.toString().padLeft(2, '0');
  final t = time.toLocal();
  final stamp =
      '${t.year}${two(t.month)}${two(t.day)}-'
      '${two(t.hour)}${two(t.minute)}${two(t.second)}';
  return '$name-$stamp.jpg';
}

/// [name] made safe as the start of a file name: characters not allowed in
/// file names (and control characters) dropped, spaces collapsed and
/// trimmed, leading dots dropped, at most 100 characters; "Filbert" if
/// nothing is left. Shared by Export and Share photos (m6-design §4.2).
String safeFileStem(String name) {
  var stem = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F\x7F]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  // Leading dots make hidden files.
  stem = stem.replaceFirst(RegExp(r'^\.+'), '').trim();
  if (stem.runes.length > 100) {
    stem = String.fromCharCodes(stem.runes.take(100)).trim();
  }
  return stem.isEmpty ? 'Filbert' : stem;
}
