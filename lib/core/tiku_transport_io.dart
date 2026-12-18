import 'dart:convert';
import 'dart:io';

/// GET 官方题库接口（JSONP）并返回 UTF-8 文本。
Future<String> fetchTikuJsonp(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json, text/javascript, */*; q=0.01');
    request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 (Macintosh; Intel Mac OS X) MhxyHelper/0.1');
    request.headers.set(HttpHeaders.refererHeader, 'https://xyq.163.com/tools/tk.html');
    final response = await request.close().timeout(const Duration(seconds: 8));
    final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('官方题库返回异常状态 ${response.statusCode}', uri: uri);
    }
    return body;
  } finally {
    client.close(force: true);
  }
}
