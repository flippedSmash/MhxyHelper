import 'dart:typed_data';

Future<String> fetchDungeonGuideFeed() => Future.error(UnsupportedError('当前平台不支持获取攻略数据'));

Future<String> fetchDsFeed(String feedId) => Future.error(UnsupportedError('当前平台不支持获取攻略数据'));

Future<Uint8List> fetchDsImage(String url) => Future.error(UnsupportedError('当前平台不支持加载攻略图片'));
