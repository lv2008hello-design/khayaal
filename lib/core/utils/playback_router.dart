import 'package:flutter/widgets.dart';
import '../../controllers/app_scope.dart';
import '../../models/track.dart';

/// Routes track taps directly to Velvet's own [PlayerController] (Media3 engine).
///
/// The official YouTube IFrame player and external YouTube redirects have been
/// removed. Non-streamable metadata-only items report an honest unavailable
/// message via `PlayerController.lastError` instead of pretending to play.
Future<void> playOrOpenTrack(
  BuildContext context, {
  required Track track,
  List<Track>? contextQueue,
}) async {
  await AppScope.of(context).player.playTrack(
        track,
        contextQueue: contextQueue,
      );
}
