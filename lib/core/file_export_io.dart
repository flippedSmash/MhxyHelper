import 'dart:io';

String get _home => Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';

/// Writes the generated `.mhxy.json` script file into `~/MhxyHelper/scripts/`.
String saveScriptFile(String fileName, String content) {
  final dir = Directory('$_home${Platform.pathSeparator}MhxyHelper${Platform.pathSeparator}scripts');
  try {
    dir.createSync(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    file.writeAsStringSync(content);
    return '~/MhxyHelper/scripts/$fileName';
  } catch (_) {
    return '~/MhxyHelper/scripts/$fileName';
  }
}

String saveScriptFilePath(String fileName) => '~/MhxyHelper/scripts/$fileName';
