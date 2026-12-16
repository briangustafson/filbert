import '../../export/domain/gallery_file_name.dart';

/// The names of [count] shared photos (m6-design §4.2):
/// `<project name> 1.jpg`, `<project name> 2.jpg`… in order, the name
/// cleaned by [safeFileStem]. A name for which [exists] is true gets
/// ` (2)`, ` (3)`… before `.jpg`, so nothing is overwritten.
List<String> shareFileNames(
  String projectName,
  int count, {
  bool Function(String name) exists = _never,
}) {
  final stem = safeFileStem(projectName);
  final taken = <String>{};
  bool used(String name) => taken.contains(name) || exists(name);
  return [
    for (var n = 1; n <= count; n++)
      () {
        var name = '$stem $n.jpg';
        for (var k = 2; used(name); k++) {
          name = '$stem $n ($k).jpg';
        }
        taken.add(name);
        return name;
      }(),
  ];
}

bool _never(String _) => false;
