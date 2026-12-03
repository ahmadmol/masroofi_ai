import 'package:flutter/material.dart';

/// نوع الإشعار
enum NotificationType {
  dailyReminder('daily_reminder', 'تذكير يومي', Icons.notifications_active_rounded),
  budgetAlert('budget_alert', 'تنبيه ميزانية', Icons.warning_amber_rounded),
  debtDueAlert('debt_alert', 'تنبيه استحقاق دين', Icons.event_note_rounded),
  systemNotice('system_notice', 'إشعار نظام', Icons.info_outline_rounded),
  transactionLogged('transaction_logged', 'حركة مسجلة', Icons.receipt_long_rounded);

  const NotificationType(this.code, this.displayName, this.icon);
  final String code;
  final String displayName;
  final IconData icon;
}

/// بند إشعار محلي داخل التطبيق
class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAtUtc,
    this.isRead = false,
    this.targetRoute,
    this.metadata = const {},
  });

  final String id;
  final NotificationType type;
  final String title;
  final String body;
  final DateTime createdAtUtc;
  final bool isRead;
  final String? targetRoute;
  final Map<String, dynamic> metadata;

  NotificationItem copyWith({
    String? id,
    NotificationType? type,
    String? title,
    String? body,
    DateTime? createdAtUtc,
    bool? isRead,
    String? targetRoute,
    Map<String, dynamic>? metadata,
  }) {
    return NotificationItem(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      body: body ?? this.body,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      isRead: isRead ?? this.isRead,
      targetRoute: targetRoute ?? this.targetRoute,
      metadata: metadata ?? this.metadata,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.code,
        'title': title,
        'body': body,
        'createdAtUtc': createdAtUtc.toIso8601String(),
        'isRead': isRead,
        'targetRoute': targetRoute,
        'metadata': metadata,
      };

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    return NotificationItem(
      id: json['id'] as String,
      type: NotificationType.values.firstWhere(
        (t) => t.code == json['type'],
        orElse: () => NotificationType.systemNotice,
      ),
      title: json['title'] as String,
      body: json['body'] as String,
      createdAtUtc: DateTime.parse(json['createdAtUtc'] as String),
      isRead: (json['isRead'] as bool?) ?? false,
      targetRoute: json['targetRoute'] as String?,
      metadata: (json['metadata'] as Map<String, dynamic>?) ?? {},
    );
  }
}
