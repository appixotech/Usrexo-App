import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Single source of truth for public HTTPS legal URLs.
/// Deploy `Usrexo-Legal/` to Vercel and update `baseUrl` if you attach a custom domain (e.g. https://usrexo.in).
class LegalUrls {
  static const String baseUrl = 'https://usrexo-legal.vercel.app';
  static const String home = baseUrl;
  static const String privacy = '$baseUrl/privacy';
  static const String terms = '$baseUrl/terms';
  static const String refundPolicy = '$baseUrl/refund-policy';
  static const String depositPolicy = '$baseUrl/refund-policy#deposit';
  static const String deleteAccount = '$baseUrl/delete-account';
  static const String contact = '$baseUrl/contact';
}

Future<void> openLegalUrl(BuildContext context, String url) async {
  final uri = Uri.parse(url);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final launched = await launchUrl(
      uri,
      mode: LaunchMode.inAppWebView,
      webViewConfiguration: const WebViewConfiguration(
        enableJavaScript: true,
        enableDomStorage: false,
      ),
    );
    if (!launched) {
      await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    }
  } catch (_) {
    messenger.showSnackBar(
      SnackBar(content: Text('Could not open link: $url')),
    );
  }
}
