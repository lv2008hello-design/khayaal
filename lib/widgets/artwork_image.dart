import 'dart:typed_data';
import '../services/artwork_cache.dart';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

/// Displays cached album/track/artist artwork with graceful fallback styling.
class ArtworkImage extends StatelessWidget {
  const ArtworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.borderRadius = 12,
    this.fit = BoxFit.cover,
    this.icon = Icons.music_note_rounded,
    this.iconSize,
    this.isCircular = false,
  });

  final String? imageUrl;
  final double? width;
  final double? height;
  final double borderRadius;
  final BoxFit fit;
  final IconData icon;
  final double? iconSize;
  final bool isCircular;

  int? _decodeWidth(BuildContext context) {
    if (kIsWeb || (width == null && height == null)) return null;
    final target = math.max(width ?? 0.0, height ?? 0.0) *
        MediaQuery.devicePixelRatioOf(context) * 1.5;
    if (!target.isFinite || target <= 0) return null;
    // Buckets allow lists with slightly different thumbnail sizes to share
    // decoded images. Extra room preserves quality for landscape covers.
    for (final size in const [128, 256, 512, 1024, 1536]) {
      if (target <= size) return size;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: width,
      height: height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.surfaceHighlight, AppTheme.surfaceElevated],
        ),
      ),
      child: Center(
        child: Icon(
          icon,
          color: AppTheme.primarySoft.withValues(alpha: 0.75),
          size: iconSize ?? ((width ?? 56) * 0.42).clamp(18, 56),
        ),
      ),
    );

    final Widget content;
    if (imageUrl == null || imageUrl!.isEmpty) {
      content = fallback;
    } else if (imageUrl!.startsWith('demo:')) {
      final seed = int.tryParse(imageUrl!.substring(5)) ?? 0;
      content = seed >= 1 && seed <= 6
          ? Image.asset('assets/stitch/demo_$seed.jpg',
              width: width, height: height, fit: fit)
          : CustomPaint(painter: _DemoCover(seed), child: const SizedBox.expand());
    } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      content = _ManagedCover(key: ValueKey(imageUrl), url: imageUrl!,
        width: width, height: height, fit: fit, decodeWidth: _decodeWidth(context),
        fallback: fallback);
    } else {
      content = CachedNetworkImage(
        imageUrl: imageUrl!,
        width: width,
        height: height,
        fit: fit,
        memCacheWidth: _decodeWidth(context),
        fadeInDuration: const Duration(milliseconds: 140),
        placeholder: (context, url) => fallback,
        errorWidget: (context, url, error) => fallback,
      );
    }

    if (isCircular) {
      return ClipOval(
        child: SizedBox(width: width, height: height, child: content),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(width: width, height: height, child: content),
    );
  }
}

class _DemoCover extends CustomPainter {
  const _DemoCover(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final hue = (seed * 47.0 + 282) % 360;
    Color tint(double offset, double light) =>
        HSLColor.fromAHSL(1, (hue + offset) % 360, .57, light).toColor();
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawRect(rect, Paint()..shader = LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [tint(0, .22), tint(35, .67), tint(63, .86)],
    ).createShader(rect));
    final w = size.width;
    final h = size.height;
    canvas.drawCircle(Offset(w * (.28 + seed % 3 * .2), h * .35),
        h * .18, Paint()..color = tint(60, .89));
    for (var i = 0; i < 5; i++) {
      final y = h * (.48 + i * .095);
      final path = Path()..moveTo(0, y)
        ..cubicTo(.3*w, y - h * .34, .65*w, y + h * .28, w, y - .08*h)
        ..lineTo(w, h)..lineTo(0, h)..close();
      canvas.drawPath(path, Paint()..color = tint(i * 6, .45 - i * .078));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DemoCover oldDelegate) => oldDelegate.seed != seed;
}

class _ManagedCover extends StatefulWidget {
  const _ManagedCover({super.key, required this.url, required this.width,
    required this.height, required this.fit, required this.decodeWidth,
    required this.fallback});
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? decodeWidth;
  final Widget fallback;

  @override
  State<_ManagedCover> createState() => _ManagedCoverState();
}

class _ManagedCoverState extends State<_ManagedCover> {
  late final Future<Uint8List> bytes = artworkCache.load(widget.url);

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: bytes,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (data == null) return widget.fallback;
      return Image.memory(data, width: widget.width, height: widget.height,
        fit: widget.fit, cacheWidth: widget.decodeWidth,
        errorBuilder: (_, _, _) => widget.fallback);
    },
  );
}
