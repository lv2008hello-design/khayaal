import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:just_audio/just_audio.dart' as ja;
import 'package:path_provider/path_provider.dart';
import '../controllers/app_scope.dart';
import '../core/errors/app_exceptions.dart';
import '../core/theme/app_theme.dart';
import '../models/resolved_audio_url.dart';
import '../models/track.dart';
import '../services/audio_sources/audio_source_registry.dart';
import '../services/audio_sources/newpipe_audio_source.dart';
import 'track_tile.dart';
import 'selected_listenable_builder.dart';

part 'recent_audio.dart';

// Optional catalog of independently hosted files approved for offline distribution.
// Keys are Track.uniqueKey (for example, newpipe:<videoId>). No secrets here.
const downloadFiles = <String, String>{};

Uri? downloadUri(Track track, {Map<String, String> catalog = downloadFiles}) {
  final uri = Uri.tryParse(catalog[track.uniqueKey] ?? '');
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment) {
    return null;
  }
  return uri;
}

/// Parses an HTTP `Content-Range` header of the form `bytes start-end/total`.
class ParsedContentRange {
  const ParsedContentRange({
    required this.start,
    required this.end,
    required this.total,
  });

  final int start;
  final int end;
  final int? total;

  static ParsedContentRange? parse(String? header) {
    if (header == null) return null;
    final match = RegExp(
      r'^\s*bytes\s+(\d+)-(\d+)/(\d+|\*)\s*$',
      caseSensitive: false,
    ).firstMatch(header);
    if (match == null) return null;
    final start = int.tryParse(match.group(1)!);
    final end = int.tryParse(match.group(2)!);
    final totalRaw = match.group(3)!;
    final total = totalRaw == '*' ? null : int.tryParse(totalRaw);
    if (start == null || end == null || end < start) return null;
    return ParsedContentRange(start: start, end: end, total: total);
  }
}

class DownloadJob {
  DownloadJob(this.track);
  final Track track;
  double? progress;
  bool cancelled = false;
  HttpClient? client;
}

final OfflineDownloadStore offlineDownloads = OfflineDownloadStore();

class OfflineDownloadStore extends ChangeNotifier {
  OfflineDownloadStore({
    Future<Directory> Function()? directoryProvider,
    HttpClient Function()? httpClientFactory,
    this.chunkSize = 1024 * 1024,
    this.maxFileSizeBytes = 100 * 1024 * 1024,
    this.maxRedirects = 5,
    this.requestTimeout = const Duration(seconds: 25),
  })  : _directoryProvider = directoryProvider,
        _httpClientFactory = httpClientFactory;

  final Future<Directory> Function()? _directoryProvider;
  final HttpClient Function()? _httpClientFactory;
  final int chunkSize;
  final int maxFileSizeBytes;
  final int maxRedirects;
  final Duration requestTimeout;

  final Map<String, DownloadJob> jobs = <String, DownloadJob>{};
  final Map<String, Track> saved = <String, Track>{};
  final Map<String, int> _savedExpectedSizes = <String, int>{};
  final Map<String, Track> demo = <String, Track>{};
  String? error;

  Future<void>? _readyFuture;
  Future<void> get ready => _readyFuture ??= Future.microtask(refresh);

  Future<Directory> directory() async {
    final provider = _directoryProvider;
    if (provider != null) {
      return (await provider()).create(recursive: true);
    }
    final root = await getApplicationSupportDirectory();
    return Directory('${root.path}/velvet_audio').create(recursive: true);
  }

  int _revision = 0;
  void notifySaved() => unawaited(refresh());

  Future<void> refresh() async {
    final version = ++_revision;
    try {
      final entries = <String, Track>{};
      final sizes = <String, int>{};
      if (kIsWeb) {
        entries.addAll(demo);
      } else {
        final dir = await directory();
        final files = await dir
            .list(followLinks: false)
            .where((f) =>
                f is File &&
                !f.path.endsWith('.part') &&
                !f.path.endsWith('.json'))
            .cast<File>()
            .toList();
        files.sort((a, b) => b.path.compareTo(a.path));
        for (final file in files) {
          final name = file.uri.pathSegments.last;
          var key = file.uri.toString();
          var title = name
              .replaceFirst(RegExp(r'^\d+_'), '')
              .replaceFirst(RegExp(r'\.[^.]+$'), '');
          var artist = 'Saved in Velvet';
          String? artwork;
          var duration = Duration.zero;
          int? expectedSize;
          final info = File('${file.path}.json');
          if (await info.exists()) {
            try {
              final data = jsonDecode(await info.readAsString()) as Map;
              title = (data['title'] as String?) ?? title;
              artist = (data['artist'] as String?) ?? artist;
              artwork = data['artwork'] as String?;
              key = (data['key'] as String?) ?? key;
              final durationMs = (data['durationMs'] as num?)?.toInt() ?? 0;
              if (durationMs > 0) duration = Duration(milliseconds: durationMs);
              final sizeVal = (data['size'] as num?)?.toInt();
              if (sizeVal != null && sizeVal > 0) expectedSize = sizeVal;
            } catch (_) {
              // Keep older files playable even without valid metadata.
            }
          }
          final stat = await file.stat();
          if (stat.size <= 0) continue;
          if (expectedSize != null && stat.size != expectedSize) continue;
          entries[key] = Track(
            id: file.uri.toString(),
            sourceId: 'offline',
            title: title,
            artistName: artist,
            artworkUrl: artwork,
            duration: duration,
          );
          if (expectedSize != null) sizes[key] = expectedSize;
        }
      }
      if (version != _revision) return;
      saved
        ..clear()
        ..addAll(entries);
      _savedExpectedSizes
        ..clear()
        ..addAll(sizes);
      error = null;
    } catch (e) {
      if (version == _revision) {
        error = 'Could not read app storage: ${_describeError(e)}';
      }
    }
    notifyListeners();
  }

  /// Returns a complete local offline [Track] matching [track] if one exists
  /// on disk and passes size integrity checks, or `null` otherwise.
  Future<Track?> findCompleteLocalTrack(Track track) async {
    if (track.sourceId == 'device') return null;
    await ready;
    final key = track.sourceId == 'offline' ? track.id : track.uniqueKey;
    Track? local = saved[track.uniqueKey];
    if (local == null && track.sourceId == 'offline') {
      for (final entry in saved.values) {
        if (entry.id == key) {
          local = entry;
          break;
        }
      }
      if (local == null) {
        final uri = Uri.tryParse(track.id);
        if (uri == null || uri.scheme != 'file') return null;
        try {
          final file = File.fromUri(uri);
          if (!await file.exists()) return null;
          final stat = await file.stat();
          if (stat.size <= 0) return null;
          return track;
        } catch (_) {
          return null;
        }
      }
    }
    if (local == null) return null;
    if (kIsWeb) return local;

    final uri = Uri.tryParse(local.id);
    if (uri == null || uri.scheme != 'file') return null;
    try {
      final file = File.fromUri(uri);
      if (!await file.exists()) return null;
      final stat = await file.stat();
      if (stat.size <= 0) return null;
      final expectedSize = _savedExpectedSizes[track.uniqueKey];
      if (expectedSize != null && stat.size != expectedSize) return null;
      return local;
    } catch (_) {
      return null;
    }
  }

  void cancel(DownloadJob job) {
    job.cancelled = true;
    job.client?.close(force: true);
    notifyListeners();
  }

  Future<String?> save(
    Track track, {
    AudioSourceRegistry? sourceRegistry,
    Future<ResolvedAudioUrl> Function(Track track)? resolveDownload,
  }) async {
    await ready;
    final key = track.uniqueKey;
    if (jobs.containsKey(key) || saved.containsKey(key)) return null;

    final catalogUri = downloadUri(track);
    final canResolveViaSource = resolveDownload != null ||
        (sourceRegistry != null &&
            !track.isUnsupportedSource &&
            sourceRegistry.sourceById(track.sourceId).supportsDownloads);

    if (!kIsWeb && catalogUri == null && !canResolveViaSource) {
      return 'This source has no download for this track.';
    }

    final job = DownloadJob(track);
    jobs[key] = job;
    notifyListeners();

    try {
      if (!kIsWeb && identical(this, offlineDownloads)) {
        if (await recentAudio.promote(track, this, job)) {
          await refresh();
          return error;
        }
        if (job.cancelled) return null;
      }
      if (kIsWeb) {
        for (var i = 1; i <= 10; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 80));
          if (job.cancelled) return null;
          job.progress = i / 10;
          notifyListeners();
        }
        demo[key] = track;
      } else if (catalogUri != null && resolveDownload == null) {
        await _transferChunked(
          job: job,
          resolveFreshStream: () async {
            final now = DateTime.now();
            return ResolvedAudioUrl(
              trackKey: track.uniqueKey,
              sourceId: track.sourceId,
              url: catalogUri.toString(),
              fetchedAt: now,
              expiresAt: now,
              headers: const {
                'User-Agent': NewPipeAudioSource.defaultUserAgent,
              },
            );
          },
          allow403Refresh: false,
        );
      } else {
        final resolver = resolveDownload ??
            (Track t) => sourceRegistry!.resolveDownloadUrl(t);
        await _transferChunked(
          job: job,
          resolveFreshStream: () => resolver(track),
          allow403Refresh: true,
        );
      }
      if (!job.cancelled) {
        await refresh();
      }
      return error;
    } catch (e) {
      if (job.cancelled) return null;
      return _describeError(e);
    } finally {
      jobs.remove(key);
      notifyListeners();
    }
  }

  Future<void> _transferChunked({
    required DownloadJob job,
    required Future<ResolvedAudioUrl> Function() resolveFreshStream,
    required bool allow403Refresh,
  }) async {
    final http = (_httpClientFactory ?? HttpClient.new)()
      ..connectionTimeout = const Duration(seconds: 15);
    job.client = http;

    File? partFile;
    File? pendingInfo;
    RandomAccessFile? out;

    Future<void> deleteTemp() async {
      try {
        await out?.close();
      } catch (_) {}
      out = null;
      for (final file in [partFile, pendingInfo]) {
        try {
          if (file != null && await file.exists()) await file.delete();
        } on FileSystemException {
          // Unfinished files never appear in Downloads.
        }
      }
    }

    try {
      final dir = await directory();
      var currentStream = await resolveFreshStream();
      if (job.cancelled) return;

      var currentUri = _validateHttpsUri(currentStream.url);
      var currentExt = _resolveExtension(
        format: currentStream.format,
        mimeType: currentStream.mimeType,
      );
      var currentUserAgent =
          (currentStream.headers['User-Agent'] ?? '').trim().isNotEmpty
              ? currentStream.headers['User-Agent']!.trim()
              : NewPipeAudioSource.defaultUserAgent;

      var baseId = DateTime.now().microsecondsSinceEpoch.toString();
      var targetPath = currentExt != null
          ? '${dir.path}/${baseId}_track.$currentExt'
          : null;
      partFile = targetPath != null ? File('$targetPath.part') : null;

      var downloaded = 0;
      int? totalSize;
      var retried403 = false;
      var pendingResumeCheck = false;
      var lastPercent = -1;

      Future<void> resetPartialFile({required String newExt}) async {
        try {
          await out?.close();
        } catch (_) {}
        out = null;
        if (partFile != null && await partFile!.exists()) {
          await partFile!.delete();
        }
        currentExt = newExt;
        baseId = DateTime.now().microsecondsSinceEpoch.toString();
        targetPath = '${dir.path}/${baseId}_track.$newExt';
        partFile = File('$targetPath.part');
        downloaded = 0;
        totalSize = null;
        lastPercent = -1;
        job.progress = 0;
        notifyListeners();
      }

      while (true) {
        if (job.cancelled) return;

        final rangeEnd = totalSize != null
            ? math.min(downloaded + chunkSize - 1, totalSize! - 1)
            : downloaded + chunkSize - 1;
        if (totalSize != null && downloaded >= totalSize!) {
          break;
        }

        final headers = <String, String>{
          'User-Agent': currentUserAgent,
          'Range': 'bytes=$downloaded-$rangeEnd',
        };

        final response = await _openGetWithHttpsRedirects(
          http,
          currentUri,
          headers,
        );

        final status = response.statusCode;
        if (status == HttpStatus.forbidden) {
          await response.drain<void>();
          if (!allow403Refresh || retried403) {
            throw const FormatException(
              'Download failed with HTTP 403 (Forbidden).',
            );
          }
          retried403 = true;
          final refreshed = await resolveFreshStream();
          if (job.cancelled) return;

          final freshUri = _validateHttpsUri(refreshed.url);
          final freshExt = _resolveExtension(
            format: refreshed.format,
            mimeType: refreshed.mimeType,
          );
          if (freshExt == null) {
            throw FormatException(
              'Refreshed stream returned unsupported format (${refreshed.format ?? refreshed.mimeType ?? 'unknown'}).',
            );
          }
          currentUri = freshUri;
          currentStream = refreshed;
          currentUserAgent =
              (refreshed.headers['User-Agent'] ?? '').trim().isNotEmpty
                  ? refreshed.headers['User-Agent']!.trim()
                  : NewPipeAudioSource.defaultUserAgent;

          // If format changed, cannot resume: discard partial and restart.
          if (currentExt != null && freshExt != currentExt) {
            await resetPartialFile(newExt: freshExt);
            pendingResumeCheck = false;
          } else {
            currentExt ??= freshExt;
            pendingResumeCheck = downloaded > 0;
          }
          continue;
        }

        if (status == HttpStatus.requestedRangeNotSatisfiable) {
          await response.drain<void>();
          if (totalSize != null && downloaded == totalSize) {
            break;
          }
          throw const FormatException(
            'Download failed with HTTP 416 (Range Not Satisfiable).',
          );
        }

        if (status != HttpStatus.partialContent && status != HttpStatus.ok) {
          await response.drain<void>();
          throw FormatException('Download failed with HTTP $status.');
        }

        final headerMime = response.headers.contentType?.mimeType;
        final responseExt = _resolveExtension(
          format: currentStream.format,
          mimeType: headerMime ?? currentStream.mimeType,
        );
        if (responseExt == null) {
          await response.drain<void>();
          throw FormatException(
            'The server did not return a supported audio file (${headerMime ?? 'unknown'}).',
          );
        }

        if (status == HttpStatus.ok) {
          // Server ignored Range and returned the full body.
          // If we had partial data (including after a 403 refresh), restart from byte 0.
          if (downloaded > 0 || targetPath == null || responseExt != currentExt) {
            await resetPartialFile(newExt: responseExt);
          }
          pendingResumeCheck = false;
          final cl = response.contentLength;
          if (cl > maxFileSizeBytes) {
            await response.drain<void>();
            throw const FormatException('File exceeds 100 MB limit.');
          }
          totalSize = cl >= 0 ? cl : null;
        } else {
          // 206 Partial Content
          final range = ParsedContentRange.parse(
            response.headers.value(HttpHeaders.contentRangeHeader),
          );
          if (range == null) {
            await response.drain<void>();
            throw const FormatException(
              'Server returned HTTP 206 without a valid Content-Range header.',
            );
          }
          if (range.total != null && range.total! > maxFileSizeBytes) {
            await response.drain<void>();
            throw const FormatException('File exceeds 100 MB limit.');
          }

          final formatMismatch = currentExt != null && responseExt != currentExt;
          final sizeMismatch = totalSize != null &&
              range.total != null &&
              range.total != totalSize;

          if (pendingResumeCheck && (formatMismatch || sizeMismatch)) {
            // Fresh URL after 403 has a different format or total size -> restart.
            await response.drain<void>();
            await resetPartialFile(newExt: responseExt);
            pendingResumeCheck = false;
            continue;
          }
          pendingResumeCheck = false;

          if (range.start != downloaded) {
            await response.drain<void>();
            throw FormatException(
              'Unexpected byte range from server (expected $downloaded, got ${range.start}).',
            );
          }
          if (range.total != null) {
            totalSize = range.total;
          }
          if (targetPath == null) {
            currentExt = responseExt;
            targetPath = '${dir.path}/${baseId}_track.$responseExt';
            partFile = File('$targetPath.part');
          }
        }

        final requestStart = downloaded;
        var chunkBytes = 0;

        out ??= await partFile!.open(
          mode: downloaded == 0 ? FileMode.write : FileMode.append,
        );

        await for (final chunk in response.timeout(requestTimeout)) {
          if (job.cancelled) return;
          chunkBytes += chunk.length;
          downloaded += chunk.length;
          if (downloaded > maxFileSizeBytes) {
            throw const FormatException('File exceeds 100 MB limit.');
          }
          await out!.writeFrom(chunk);
          if (totalSize != null && totalSize! > 0) {
            final percent = downloaded * 100 ~/ totalSize!;
            if (percent != lastPercent) {
              lastPercent = percent;
              job.progress = (downloaded / totalSize!).clamp(0.0, 1.0).toDouble();
              notifyListeners();
            }
          }
        }
        await out!.flush();

        if (status == HttpStatus.ok) {
          // Full response received in one shot.
          break;
        }
        if (totalSize == null) {
          // Stop when fewer bytes arrived than requested in this Range chunk.
          final requestedBytes = rangeEnd - requestStart + 1;
          if (chunkBytes < requestedBytes) break;
        }
        if (totalSize != null && downloaded >= totalSize!) {
          break;
        }
      }

      if (job.cancelled) return;

      await out?.close();
      out = null;

      if (downloaded == 0 ||
          (totalSize != null && totalSize! >= 0 && downloaded != totalSize!)) {
        throw const FormatException('Incomplete audio file. Retry the download.');
      }
      if (targetPath == null || partFile == null) {
        throw const FormatException('Could not determine destination file path.');
      }

      final track = job.track;
      final info = File('$targetPath.json');
      pendingInfo = info;
      await info.writeAsString(
        jsonEncode({
          'key': track.uniqueKey,
          'title': track.title,
          'artist': track.artistName,
          'artwork': track.artworkUrl,
          'durationMs': track.duration.inMilliseconds,
          'format': currentExt,
          'size': downloaded,
        }),
        flush: true,
      );
      if (job.cancelled) return;

      await partFile!.rename(targetPath!);
      partFile = null;
      pendingInfo = null;
    } finally {
      if (partFile != null || pendingInfo != null) {
        await deleteTemp();
      } else {
        try {
          await out?.close();
        } catch (_) {}
      }
      http.close(force: true);
    }
  }

  Future<HttpClientResponse> _openGetWithHttpsRedirects(
    HttpClient http,
    Uri initialUri,
    Map<String, String> headers,
  ) async {
    var uri = _validateHttpsUri(initialUri.toString());
    for (var i = 0; i <= maxRedirects; i++) {
      final request = await http.getUrl(uri).timeout(requestTimeout);
      request.followRedirects = false;
      for (final entry in headers.entries) {
        request.headers.set(entry.key, entry.value);
      }
      final response = await request.close().timeout(requestTimeout);
      final code = response.statusCode;
      if (code == HttpStatus.movedPermanently ||
          code == HttpStatus.found ||
          code == HttpStatus.seeOther ||
          code == HttpStatus.temporaryRedirect ||
          code == HttpStatus.permanentRedirect) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || location.trim().isEmpty) {
          throw FormatException('HTTP $code redirect missing Location header.');
        }
        final next = uri.resolve(location.trim());
        if (next.scheme.toLowerCase() != 'https' || next.host.isEmpty) {
          throw const FormatException(
            'Blocked non-HTTPS redirect during download.',
          );
        }
        if (i == maxRedirects) {
          throw const FormatException('Too many redirects during download.');
        }
        uri = next;
        continue;
      }
      return response;
    }
    throw const FormatException('Too many redirects during download.');
  }

  static Uri _validateHttpsUri(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      throw const FormatException('Download URL must use HTTPS.');
    }
    return uri;
  }

  static String? _resolveExtension({
    String? format,
    String? mimeType,
  }) {
    final fromNewPipe = NewPipeAudioSource.downloadExtensionForStream(
      format: format,
      mimeType: mimeType,
    );
    if (fromNewPipe != null) return fromNewPipe;

    final mime = (mimeType ?? '').trim().toLowerCase().split(';').first.trim();
    const otherTypes = {
      'audio/mpeg': 'mp3',
      'audio/mp3': 'mp3',
      'audio/ogg': 'ogg',
      'audio/wav': 'wav',
      'audio/x-wav': 'wav',
      'audio/flac': 'flac',
      'audio/aac': 'aac',
    };
    return otherTypes[mime];
  }

  static String _describeError(Object error) {
    if (error is AppException) return error.userMessage;
    if (error is FormatException) return error.message;
    if (error is SocketException) {
      return error.message.isNotEmpty
          ? 'Network error: ${error.message}'
          : 'Network error while downloading.';
    }
    if (error is HttpException) {
      return error.message.isNotEmpty
          ? 'HTTP error: ${error.message}'
          : 'HTTP error while downloading.';
    }
    if (error is TimeoutException) {
      return 'Download timed out. Please try again.';
    }
    final text = error.toString().trim();
    return text.isNotEmpty ? text : 'Download failed.';
  }
}

class PlayerDownloadButton extends StatefulWidget {
  const PlayerDownloadButton({super.key, required this.track});
  final Track track;
  @override
  State<PlayerDownloadButton> createState() => _PlayerDownloadButtonState();
}

class _PlayerDownloadButtonState extends State<PlayerDownloadButton> {
  @override
  void initState() {
    super.initState();
    unawaited(offlineDownloads.ready);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: offlineDownloads,
        builder: (context, _) {
          final track = widget.track;
          final job = offlineDownloads.jobs[track.uniqueKey];
          final done = track.sourceId == 'offline' ||
              track.sourceId == 'device' ||
              offlineDownloads.saved.containsKey(track.uniqueKey);
          return IconButton(
            tooltip: done
                ? 'Saved on device'
                : job != null
                    ? 'Cancel download'
                    : 'Download audio',
            onPressed: done
                ? null
                : () async {
                    if (job != null) {
                      offlineDownloads.cancel(job);
                      return;
                    }
                    final scope = AppScope.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    final message = await offlineDownloads.save(
                      track,
                      sourceRegistry: scope.sourceRegistry,
                    );
                    if (message != null && messenger.mounted) {
                      messenger
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text(message)));
                    }
                  },
            icon: job == null
                ? Icon(
                    done
                        ? Icons.download_done_rounded
                        : Icons.download_rounded,
                    color: AppTheme.primarySoft,
                    size: 28,
                  )
                : SizedBox.square(
                    dimension: 24,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: job.progress,
                          strokeWidth: 2,
                        ),
                        const Icon(Icons.close, size: 14),
                      ],
                    ),
                  ),
          );
        },
      );
}

/// Sliver UI for saved files. Only visible song rows are mounted.
class OfflineFilesSliver extends StatefulWidget {
  const OfflineFilesSliver({super.key});
  @override
  State<OfflineFilesSliver> createState() => _OfflineFilesState();
}

class _OfflineFilesState extends State<OfflineFilesSliver> {
  String? message;
  @override
  void initState() {
    super.initState();
    unawaited(offlineDownloads.ready);
  }

  Future<void> remove(Track track) async {
    final scope = AppScope.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete offline copy?'),
        content: Text(
          '${track.title} will also be removed from favourites, playlists and the queue. If this is the current song, the queue will be cleared.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    try {
      final player = scope.player;
      if (player.currentTrack?.uniqueKey == track.uniqueKey) {
        await player.clearQueue(keepCurrent: false);
      } else {
        for (var i = player.queue.length - 1; i >= 0; i--) {
          if (player.queue[i].uniqueKey == track.uniqueKey) {
            await player.removeFromQueue(i);
          }
        }
      }
      if (kIsWeb) {
        offlineDownloads.demo.remove(track.uniqueKey);
        offlineDownloads.notifySaved();
        return;
      }
      final file = File.fromUri(Uri.parse(track.id));
      await file.delete();
      offlineDownloads.notifySaved();
      final info = File('${file.path}.json');
      if (await info.exists()) await info.delete();
      await scope.library.removePlay(track);
      if (scope.library.isLiked(track)) await scope.library.toggleLike(track);
      for (final list in scope.library.userPlaylists) {
        if (list.tracks.any((t) => t.uniqueKey == track.uniqueKey)) {
          await scope.library.removeTrackFromPlaylist(list.id, track);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => message = 'Could not finish removing the download: $e',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = AppScope.of(context).player;
    return SliverMainAxisGroup(slivers: [
      // Download progress is isolated from the saved-song list below.
      SliverToBoxAdapter(child: ListenableBuilder(
        listenable: offlineDownloads,
        builder: (context, _) => Column(children: [
          if (offlineDownloads.error != null)
            ListTile(title: Text(offlineDownloads.error!)),
          if (message != null) ListTile(title: Text(message!)),
          for (final job in offlineDownloads.jobs.values)
            ListTile(
              key: ValueKey(job.track.uniqueKey),
              title: Text(job.track.title, maxLines: 1,
                overflow: TextOverflow.ellipsis),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(value: job.progress),
                  const SizedBox(height: 4),
                  Text(job.progress == null ? 'Preparing download...'
                    : 'Downloading ${(job.progress! * 100).round()}%'),
                ],
              ),
              trailing: IconButton(
                tooltip: 'Cancel download',
                onPressed: () => offlineDownloads.cancel(job),
                icon: const Icon(Icons.close),
              ),
            ),
          if (offlineDownloads.saved.isEmpty &&
              offlineDownloads.jobs.isEmpty && offlineDownloads.error == null)
            const ListTile(title: Text('No downloads yet')),
        ]),
      )),
      SelectedListenableBuilder<List<Track>>(
        listenable: offlineDownloads,
        select: () => offlineDownloads.saved.values.toList(),
        equals: (a, b) => listEquals(a, b),
        builder: (context, files, _) => SliverList.builder(
          itemCount: files.length,
          itemBuilder: (context, index) {
            final track = files[index];
            return TrackTile(
              key: ValueKey(track.uniqueKey),
              track: track,
              showLikeButton: false,
              trailing: IconButton(
                tooltip: 'Delete offline copy',
                onPressed: () => remove(track),
                icon: const Icon(Icons.delete_outline),
              ),
              onTap: () => player.playTrack(track, contextQueue: files),
            );
          },
        ),
      ),
      if (!kIsWeb) const SliverToBoxAdapter(child: Divider()),
    ]);
  }
}
