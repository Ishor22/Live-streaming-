typedef Json = Map<String, dynamic>;

int _int(Object? v) => (v as num?)?.toInt() ?? 0;

class User {
  User.fromJson(Json j)
    : id = j['id'] as String,
      username = j['username'] as String? ?? '',
      displayName = j['displayName'] as String? ?? '',
      avatarUrl = j['avatarUrl'] as String?,
      followers = _int(j['followers']),
      following = _int(j['following']),
      likes = _int(j['likes']),
      isFollowing = j['isFollowing'] as bool? ?? false,
      isBlocked = j['isBlocked'] as bool? ?? false,
      liveStreamId = j['liveStreamId'] as String?,
      liveViewers = _int(j['liveViewers']),
      email = j['email'] as String?;

  final String id, username, displayName;
  final String? avatarUrl, liveStreamId, email;
  final int followers, following, likes, liveViewers;
  final bool isFollowing, isBlocked;

  bool get isLive => liveStreamId != null;
}

class LiveStream {
  LiveStream.fromJson(Json j)
    : id = j['id'] as String,
      title = j['title'] as String,
      status = j['status'] as String,
      thumbnailUrl = j['thumbnailUrl'] as String?,
      viewerCount = _int(j['viewerCount']),
      peakViewers = _int(j['peakViewers']),
      totalViews = _int(j['totalViews']),
      likeCount = _int(j['likeCount']),
      startedAt = DateTime.tryParse(j['startedAt'] as String? ?? ''),
      host = User.fromJson(j['host'] as Json);

  final String id, title, status;
  final String? thumbnailUrl;
  final int viewerCount, peakViewers, totalViews, likeCount;
  final DateTime? startedAt;
  final User host;

  bool get isLive => status == 'live';
}

class Comment {
  Comment.fromJson(Json j) : id = _int(j['id']), body = j['body'] as String, user = User.fromJson(j['user'] as Json);

  final int id;
  final String body;
  final User user;
}

List<T> listOf<T>(Object? raw, T Function(Json) parse) => [for (final item in raw as List) parse(item as Json)];

/// 950 -> "950", 2500 -> "2.5K", 1200000 -> "1.2M".
String compactCount(int n) {
  String short(double v, String unit) => '${v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}$unit';
  if (n < 1000) return '$n';
  if (n < 999950) return short(n / 1000, 'K');
  return short(n / 1000000, 'M');
}

String viewerLabel(int n) => '${compactCount(n)} ${n == 1 ? 'viewer' : 'viewers'}';
