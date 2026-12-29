import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    super.key,
    required this.message,
    this.title = 'Something went wrong',
    this.icon = Icons.wifi_off_rounded,
    this.onRetry,
    this.retryLabel = 'Try again',
  });

  final String title;
  final String message;
  final IconData icon;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final offline = message == 'Connection error';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (offline)
              Image.asset('assets/stitch/no_internet.gif', width: 144, height: 144,
                excludeFromSemantics: true)
            else Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppTheme.error.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppTheme.error, size: 32),
            ),
            const SizedBox(height: 16),
            Text(
              offline ? message : title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              offline ? 'Check your Wi-Fi or mobile data and try again.' : message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(retryLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
