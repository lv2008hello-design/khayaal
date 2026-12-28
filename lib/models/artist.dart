/// Represents an artist/creator from an authorized music source.
class Artist {
  const Artist({
    required this.id,
    required this.sourceId,
    required this.name,
    this.handle,
    this.bio,
    this.location,
    this.avatarUrl,
    this.coverUrl,
    this.followerCount = 0,
    this.trackCount = 0,
    this.isVerified = false,
  });

  final String id;
  final String sourceId;
  final String name;
  final String? handle;
  final String? bio;
  final String? location;
  final String? avatarUrl;
  final String? coverUrl;
  final int followerCount;
  final int trackCount;
  final bool isVerified;

  String get uniqueKey => '$sourceId:$id';
}
