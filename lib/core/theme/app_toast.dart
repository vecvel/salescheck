import 'package:flutter/material.dart';
import 'app_icons.dart';
import 'package:toastification/toastification.dart';
import 'colors.dart';

class AppToast {
  static void showSuccess(
    BuildContext context, {
    required String title,
    String? description,
    Duration duration = const Duration(seconds: 3),
  }) {
    _show(
      context,
      type: ToastificationType.success,
      color: context.palette.success,
      title: title,
      description: description,
      duration: duration,
    );
  }

  static void showError(
    BuildContext context, {
    required String title,
    String? description,
    Duration duration = const Duration(seconds: 3),
  }) {
    _show(
      context,
      type: ToastificationType.error,
      color: context.palette.danger,
      title: title,
      description: description,
      duration: duration,
    );
  }

  /// [actionLabel] with [onAction] adds a tappable action under the
  /// description; tapping it closes the toast and runs [onAction].
  static void showInfo(
    BuildContext context, {
    required String title,
    String? description,
    Duration duration = const Duration(seconds: 3),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _show(
      context,
      type: ToastificationType.info,
      color: context.palette.accentInk,
      title: title,
      description: description,
      duration: duration,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }

  static void _show(
    BuildContext context, {
    required ToastificationType type,
    required Color color,
    required String title,
    String? description,
    required Duration duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final p = context.palette;
    ToastificationItem? item;
    final Widget? action = (actionLabel != null && onAction != null)
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              final shown = item;
              if (shown != null) toastification.dismiss(shown);
              onAction();
            },
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 2),
              child: Text(
                actionLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: color,
                ),
              ),
            ),
          )
        : null;
    final Widget? descriptionText = description != null
        ? Text(
            description,
            style: TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 12.5,
              color: p.textSecondary,
            ),
          )
        : null;
    item = toastification.show(
      context: context,
      type: type,
      style: ToastificationStyle.flat,
      backgroundColor: p.card,
      foregroundColor: p.textPrimary,
      primaryColor: color,
      icon: AppIcon(_iconFor(type), color: color, size: 22),
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Colors.transparent, width: 0),
      boxShadow: [
        BoxShadow(
          color: p.textPrimary.withValues(alpha: 0.08),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
          color: p.textPrimary,
        ),
      ),
      description: action == null
          ? descriptionText
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [?descriptionText, action],
            ),
      autoCloseDuration: duration,
    );
  }

  static AppIconData _iconFor(ToastificationType type) {
    if (type == ToastificationType.success) return AppIcons.paid;
    if (type == ToastificationType.error) return AppIcons.alert;
    return AppIcons.info;
  }
}
