import 'dart:io';

import 'package:flutter/services.dart';
import 'package:git_dart/git_dart.dart';

class SystemProxy {
  SystemProxy._(this.host, this.port);

  final String host;
  final int port;

  String get authority {
    final formattedHost = host.contains(':') && !host.startsWith('[')
        ? '[$host]'
        : host;
    return '$formattedHost:$port';
  }

  static const _channel = MethodChannel('note_and_note/update');
  static SystemProxy? cached;

  static Future<SystemProxy?> read() async => cached ??= await _read();

  Map<String, Object>? toMessage() => {'host': host, 'port': port};

  static Future<SystemProxy?> _read() async {
    if (!Platform.isAndroid) {
      return null;
    }
    try {
      final proxy = await _channel.invokeMapMethod<String, dynamic>(
        'httpProxy',
      );
      final host = proxy?['host'];
      final port = proxy?['port'];
      if (host is String && host.isNotEmpty && port is int && port > 0) {
        return SystemProxy._(host, port);
      }
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
    return null;
  }
}

SystemProxy? systemProxyFromMessage(Map<String, Object?>? message) {
  final host = message?['host'];
  final port = message?['port'];
  if (host is String && host.isNotEmpty && port is int && port > 0) {
    return SystemProxy._(host, port);
  }
  return null;
}

void installSystemProxy(Map<String, Object?>? message) {
  SystemProxy.cached = systemProxyFromMessage(message);
}

String findSystemProxy(Uri uri) {
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    return 'DIRECT';
  }
  final proxy = SystemProxy.cached;
  return proxy == null ? 'DIRECT' : 'PROXY ${proxy.authority}';
}

void useSystemProxyHttpClient() {
  useGitHttpClient(() => _ProxiedHttpClient());
}

class _ProxiedHttpClient implements GitHttpClient {
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..findProxy = findSystemProxy;

  @override
  Future<GitHttpResponse> send({
    required String method,
    required Uri url,
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    final request = await _client.openUrl(method, url);
    headers.forEach(request.headers.set);
    if (body != null) {
      request.add(body);
    }
    return _ProxiedHttpResponse(await request.close());
  }

  @override
  void close() {
    _client.close(force: true);
  }
}

class _ProxiedHttpResponse implements GitHttpResponse {
  _ProxiedHttpResponse(this._response);

  final HttpClientResponse _response;

  @override
  int get statusCode => _response.statusCode;

  @override
  String? header(String name) => _response.headers.value(name);

  @override
  Stream<List<int>> get body => _response;
}
