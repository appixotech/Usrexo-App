import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/usrexo_theme.dart';

final _inrFormatter = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);

String formatINR(num? value) => _inrFormatter.format(value ?? 0);

/// Safe null-aware map lookup helpers (Dart has no `?[...]` operator).
dynamic mapVal(dynamic map, String key) => map is Map ? map[key] : null;
String mapStr(dynamic map, String key, [String fallback = '']) {
  final v = mapVal(map, key);
  return v?.toString() ?? fallback;
}
dynamic mapPath(dynamic root, List<String> keys) {
  dynamic cur = root;
  for (final k in keys) {
    if (cur is Map) {
      cur = cur[k];
    } else {
      return null;
    }
  }
  return cur;
}

class UsrexoImage extends StatelessWidget {
  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;
  final IconData fallbackIcon;

  const UsrexoImage({
    super.key,
    this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 12,
    this.fallbackIcon = Icons.photo_camera_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final raw = url?.trim() ?? '';
    final isNetwork = raw.startsWith('http://') || raw.startsWith('https://');
    final assetPath = raw.startsWith('assets/')
        ? raw
        : (raw.startsWith('/images/') ? 'assets$raw' : null);

    Widget child;
    if (isNetwork) {
      child = CachedNetworkImage(
        imageUrl: raw,
        width: width,
        height: height,
        fit: fit,
        placeholder: (_, __) => _placeholder(),
        errorWidget: (_, __, ___) => _placeholder(),
      );
    } else if (assetPath != null) {
      child = Image.asset(
        assetPath,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _placeholder(),
      );
    } else {
      child = _placeholder();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: child,
    );
  }

  Widget _placeholder() => Container(
        width: width,
        height: height,
        color: UsrexoColors.ivory,
        alignment: Alignment.center,
        child: Icon(fallbackIcon, size: 28, color: UsrexoColors.navy.withValues(alpha: 0.55)),
      );
}

class StatusBadge extends StatelessWidget {
  final String status;
  const StatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      'APPROVED' || 'ACTIVE' || 'PAID' || 'VERIFIED' => (const Color(0xFFECFDF5), const Color(0xFF065F46)),
      'PENDING_APPROVAL' || 'PENDING' => (const Color(0xFFFFFBEB), const Color(0xFF92400E)),
      'PAYMENT_PENDING' => (const Color(0xFFFFF7ED), const Color(0xFF9A3412)),
      'CONFIRMED' => (const Color(0xFFEEF2FF), const Color(0xFF3730A3)),
      'RETURN_PENDING' => (const Color(0xFFFAF5FF), const Color(0xFF6B21A8)),
      'COMPLETED' => (UsrexoColors.navySoft, UsrexoColors.navy),
      'REJECTED' || 'SUSPENDED' || 'DISPUTED' || 'ON_HOLD' => (const Color(0xFFFFF1F2), const Color(0xFFBE123C)),
      _ => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        status.replaceAll('_', ' '),
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class EmptyStateCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: UsrexoColors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: UsrexoColors.ivoryBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 42, color: Colors.black26),
              const SizedBox(height: 10),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: UsrexoColors.navy)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 14),
                ElevatedButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
