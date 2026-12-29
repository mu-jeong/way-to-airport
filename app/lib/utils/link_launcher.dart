import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class LinkLauncher {
  static Future<void> open(BuildContext context, String urlString) async {
    final uri = Uri.tryParse(urlString.trim());
    if (uri == null) return;

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        final fallback = await launchUrl(
          uri,
          mode: LaunchMode.platformDefault,
        );
        if (!fallback && context.mounted) {
          _showError(context);
        }
      }
    } catch (_) {
      if (context.mounted) {
        _showError(context);
      }
    }
  }

  static void _showError(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('브라우저 링크를 열 수 없습니다. 네트워크나 브라우저 앱을 확인해 주세요.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
