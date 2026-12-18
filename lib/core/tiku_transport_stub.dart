/// 网页预览等没有 dart:io 的环境无法直连官方题库接口。
Future<String> fetchTikuJsonp(Uri uri) async {
  throw StateError('网页预览暂不支持访问官方题库，请使用桌面版（macOS / Windows）');
}
