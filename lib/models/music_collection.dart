import 'track.dart';

/// Represents a playlist or album (either from an authorized source or user-created).
class MusicCollection {
  const MusicCollection({
    required this.id,
    required this.sourceId,
    required this.title,
    this.description,
    this.artworkUrl,
    this.ownerName,
    this.isAlbum = false,
    this.isUserCreated = false,
    this.trackCount = 0,
    this.tracks = const [],
  });

  final String id;
  final String sourceId;
  final String title;
  final String? description;
  final String? artworkUrl;
  final String? ownerName;
  final bool isAlbum;
  final bool isUserCreated;
  final int trackCount;
  final List<Track> tracks;

  String get uniqueKey => '$sourceId:${isAlbum ? "album" : "playlist"}:$id';

  String? get displayArtwork {
    if (artworkUrl != null && artworkUrl!.isNotEmpty) return artworkUrl;
    for (final t in tracks) {
      if (t.artworkUrl != null && t.artworkUrl!.isNotEmpty) return t.artworkUrl;
    }
    return null;
  }

  int get effectiveTrackCount => tracks.isNotEmpty ? tracks.length : trackCount;

  MusicCollection copyWith({
    String? id,
    String? sourceId,
    String? title,
    String? description,
    String? artworkUrl,
    String? ownerName,
    bool? isAlbum,
    bool? isUserCreated,
    int? trackCount,
    List<Track>? tracks,
  }) {
    return MusicCollection(
      id: id ?? this.id,
      sourceId: sourceId ?? this.sourceId,
      title: title ?? this.title,
      description: description ?? this.description,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      ownerName: ownerName ?? this.ownerName,
      isAlbum: isAlbum ?? this.isAlbum,
      isUserCreated: isUserCreated ?? this.isUserCreated,
      trackCount: trackCount ?? this.trackCount,
      tracks: tracks ?? this.tracks,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sourceId': sourceId,
      'title': title,
      'description': description,
      'artworkUrl': artworkUrl,
      'ownerName': ownerName,
      'isAlbum': isAlbum,
      'isUserCreated': isUserCreated,
      'trackCount': effectiveTrackCount,
      'tracks': tracks.map((t) => t.toJson()).toList(),
    };
  }

  factory MusicCollection.fromJson(Map<String, dynamic> json) {
    final rawTracks = json['tracks'];
    final parsedTracks = rawTracks is List
        ? rawTracks
            .whereType<Map>()
            .map((e) => Track.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <Track>[];

    return MusicCollection(
      id: json['id']?.toString() ?? '',
      sourceId: json['sourceId']?.toString() ?? 'local',
      title: json['title']?.toString() ?? 'Untitled',
      description: json['description']?.toString(),
      artworkUrl: json['artworkUrl']?.toString(),
      ownerName: json['ownerName']?.toString(),
      isAlbum: json['isAlbum'] as bool? ?? false,
      isUserCreated: json['isUserCreated'] as bool? ?? false,
      trackCount: (json['trackCount'] as num?)?.toInt() ?? parsedTracks.length,
      tracks: parsedTracks,
    );
  }
}
