/// Converts one user input to an existing search or a safe video-import URL.
/// This helper is deterministic and never makes an API call.
class SimpleRecipeInput {
  const SimpleRecipeInput._();

  static final _videoId = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final _urlLike = RegExp(
    r'^(https?://|www\.|(?:m\.)?youtube\.com/|youtu\.be/)',
    caseSensitive: false,
  );

  static String? youtubeUrl(String value) {
    var raw = value.trim();
    if (!_urlLike.hasMatch(raw)) return null;
    if (!raw.contains('://')) raw = 'https://$raw';
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    final host = uri.host.toLowerCase();
    final segments = uri.pathSegments;
    String? id;
    if (host == 'youtu.be' && segments.length == 1) {
      id = segments.first;
    } else if (['youtube.com', 'www.youtube.com', 'm.youtube.com']
        .contains(host)) {
      if (uri.path == '/watch') {
        id = uri.queryParameters['v'];
      } else if (segments.length == 2 &&
          ['shorts', 'live', 'embed'].contains(segments.first)) {
        id = segments.last;
      }
    }
    if (id == null || !_videoId.hasMatch(id)) return null;
    return Uri.https('www.youtube.com', '/watch', {'v': id}).toString();
  }

  /// Null means empty, oversized or an unsupported URL.
  static Uri? destination(String value) {
    final raw = value.trim();
    if (raw.isEmpty || raw.length > 2048) return null;
    if (_urlLike.hasMatch(raw) || raw.contains('://')) {
      final url = youtubeUrl(raw);
      return url == null
          ? null
          : Uri(path: '/simple/import', queryParameters: {'url': url});
    }
    final query = raw.replaceAll(RegExp(r'[,，\s]+'), ' ').trim();
    if (query.isEmpty || query.length > 120) return null;
    return Uri(path: '/search', queryParameters: {'q': query});
  }
}
