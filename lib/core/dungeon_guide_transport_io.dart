import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const dungeonGuideFeedId = '61ad6095849ee200016d0c1e';

Uri _facadeUri(String feedId) {
  return Uri.https('inf.ds.163.com', '/v1/web/feed/basic/facade', {'feedId': feedId});
}

Future<String> fetchDungeonGuideFeed() => fetchDsFeed(dungeonGuideFeedId);

Future<String> fetchDsFeed(String feedId) async {
  final uri = _facadeUri(feedId);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json, text/plain, */*');
    request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 (Macintosh; Intel Mac OS X) MhxyHelper/0.1');
    request.headers.set(HttpHeaders.refererHeader, 'https://ds.163.com/');
    final response = await request.close().timeout(const Duration(seconds: 8));
    final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('攻略接口返回异常状态 ${response.statusCode}', uri: uri);
    }
    return body;
  } finally {
    client.close(force: true);
  }
}

Future<Uint8List> fetchDsImage(String url) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
    throw FormatException('图片地址无效');
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
    request.headers.set(HttpHeaders.acceptHeader, 'image/avif,image/webp,image/png,image/*,*/*;q=0.8');
    request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 (Macintosh; Intel Mac OS X) MhxyHelper/0.1');
    request.headers.set(HttpHeaders.refererHeader, 'https://ds.163.com/');
    final response = await request.close().timeout(const Duration(seconds: 8));
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('图片加载失败（${response.statusCode}）', uri: uri);
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(const Duration(seconds: 12))) {
      builder.add(chunk);
      if (builder.length > 24 * 1024 * 1024) {
        throw HttpException('图片体积超出限制', uri: uri);
      }
    }
    return builder.takeBytes();
  } finally {
    client.close(force: true);
  }
}
