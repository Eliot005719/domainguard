import 'package:flutter/foundation.dart';

enum ProtectionState {
  disabled,
  permissionRequired,
  starting,
  protected,
  error,
  stopped,
}

enum RuleAction { block, allow }

enum RuleTiming { always, scheduled }

enum KeywordMatchMode { exact, contains, word }

enum PolicyEventType {
  dnsQuery('DNS_QUERY'),
  destination('DESTINATION'),
  searchKeyword('SEARCH_KEYWORD'),
  appNetwork('APP_NETWORK'),
  appLaunch('APP_LAUNCH');

  const PolicyEventType(this.wireValue);
  final String wireValue;
}

@immutable
class ScheduleWindowModel {
  const ScheduleWindowModel({
    required this.weekdays,
    required this.startHour,
    required this.startMinute,
    required this.endHour,
    required this.endMinute,
  });

  /// 0 = Monday .. 6 = Sunday (matches Python Weekday enum).
  final Set<int> weekdays;
  final int startHour;
  final int startMinute;
  final int endHour;
  final int endMinute;

  bool get isOvernight =>
      (endHour * 60 + endMinute) < (startHour * 60 + startMinute);

  String get startFormatted =>
      '${startHour.toString().padLeft(2, '0')}:${startMinute.toString().padLeft(2, '0')}';

  String get endFormatted =>
      '${endHour.toString().padLeft(2, '0')}:${endMinute.toString().padLeft(2, '0')}';

  Map<String, dynamic> toPythonWindow() => {
        'weekdays': weekdays.toList()..sort(),
        'start': startFormatted,
        'end': endFormatted,
      };
}

@immutable
class PolicySchedule {
  const PolicySchedule({
    required this.id,
    required this.name,
    this.timezone = 'UTC',
    required this.windows,
    this.enabled = true,
  });

  final String id;
  final String name;
  final String timezone;
  final List<ScheduleWindowModel> windows;
  final bool enabled;

  PolicySchedule copyWith({
    String? name,
    String? timezone,
    List<ScheduleWindowModel>? windows,
    bool? enabled,
  }) {
    return PolicySchedule(
      id: id,
      name: name ?? this.name,
      timezone: timezone ?? this.timezone,
      windows: windows ?? this.windows,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toPythonSchedule() => {
        'id': id,
        'name': name,
        'timezone': timezone,
        'windows': windows.map((w) => w.toPythonWindow()).toList(),
        'enabled': enabled,
      };
}

@immutable
class PolicyCategory {
  const PolicyCategory({
    required this.id,
    required this.name,
    required this.description,
    this.isCustom = false,
    this.enabled = true,
  });

  final String id;
  final String name;
  final String description;
  final bool isCustom;
  final bool enabled;

  PolicyCategory copyWith({
    String? name,
    String? description,
    bool? enabled,
  }) {
    return PolicyCategory(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      isCustom: isCustom,
      enabled: enabled ?? this.enabled,
    );
  }
}

@immutable
class DomainRule {
  const DomainRule({
    required this.id,
    required this.domain,
    this.action = RuleAction.block,
    this.timing = RuleTiming.always,
    this.scheduleId,
    required this.categoryId,
    this.enabled = true,
    this.notes = '',
  });

  final String id;
  final String domain;
  final RuleAction action;
  final RuleTiming timing;
  final String? scheduleId;
  final String categoryId;
  final bool enabled;
  final String notes;

  DomainRule copyWith({
    String? domain,
    RuleAction? action,
    RuleTiming? timing,
    String? scheduleId,
    bool clearSchedule = false,
    String? categoryId,
    bool? enabled,
    String? notes,
  }) {
    return DomainRule(
      id: id,
      domain: domain ?? this.domain,
      action: action ?? this.action,
      timing: timing ?? this.timing,
      scheduleId: clearSchedule ? null : (scheduleId ?? this.scheduleId),
      categoryId: categoryId ?? this.categoryId,
      enabled: enabled ?? this.enabled,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toPythonRule() => {
        'id': id,
        'rule_type': 'DOMAIN',
        'target': domain,
        'action': action == RuleAction.block ? 'BLOCK' : 'ALLOW',
        'timing': timing == RuleTiming.always ? 'ALWAYS' : 'SCHEDULED',
        if (timing == RuleTiming.scheduled && scheduleId != null)
          'schedule_id': scheduleId,
        'enabled': enabled,
        'reason': notes.trim().isNotEmpty
            ? notes.trim()
            : 'Matched domain rule ($domain)',
      };
}

@immutable
class KeywordRule {
  const KeywordRule({
    required this.id,
    required this.keyword,
    this.matchMode = KeywordMatchMode.contains,
    this.action = RuleAction.block,
    this.timing = RuleTiming.always,
    this.scheduleId,
    required this.categoryId,
    this.enabled = true,
    this.caseSensitive = false,
    this.notes = '',
  });

  final String id;
  final String keyword;
  final KeywordMatchMode matchMode;
  final RuleAction action;
  final RuleTiming timing;
  final String? scheduleId;
  final String categoryId;
  final bool enabled;
  final bool caseSensitive;
  final String notes;

  KeywordRule copyWith({
    String? keyword,
    KeywordMatchMode? matchMode,
    RuleAction? action,
    RuleTiming? timing,
    String? scheduleId,
    bool clearSchedule = false,
    String? categoryId,
    bool? enabled,
    bool? caseSensitive,
    String? notes,
  }) {
    return KeywordRule(
      id: id,
      keyword: keyword ?? this.keyword,
      matchMode: matchMode ?? this.matchMode,
      action: action ?? this.action,
      timing: timing ?? this.timing,
      scheduleId: clearSchedule ? null : (scheduleId ?? this.scheduleId),
      categoryId: categoryId ?? this.categoryId,
      enabled: enabled ?? this.enabled,
      caseSensitive: caseSensitive ?? this.caseSensitive,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toPythonRule() => {
        'id': id,
        'rule_type': 'KEYWORD',
        'target': keyword,
        'action': action == RuleAction.block ? 'BLOCK' : 'ALLOW',
        'timing': timing == RuleTiming.always ? 'ALWAYS' : 'SCHEDULED',
        if (timing == RuleTiming.scheduled && scheduleId != null)
          'schedule_id': scheduleId,
        'enabled': enabled,
        'match_type': switch (matchMode) {
          KeywordMatchMode.exact => 'EXACT',
          KeywordMatchMode.contains => 'CONTAINS',
          KeywordMatchMode.word => 'WORD',
        },
        'case_sensitive': caseSensitive,
        'reason': notes.trim().isNotEmpty
            ? notes.trim()
            : 'IntentGuard matched "$keyword"',
      };
}

@immutable
class ActivityEvent {
  const ActivityEvent({
    required this.id,
    required this.timestamp,
    required this.eventType,
    required this.subject,
    required this.decision,
    required this.reason,
    this.sourceApp,
    required this.isRecorded,
  });

  final String id;
  final DateTime timestamp;
  final PolicyEventType eventType;
  final String subject;
  final String decision; // 'BLOCK' | 'ALLOW'
  final String reason;
  final String? sourceApp;

  /// True when returned by the real embedded Python engine; false for demo seed entries.
  final bool isRecorded;
}

@immutable
class EngineStatusSnapshot {
  const EngineStatusSnapshot({
    this.pythonStarted = false,
    this.initialized = false,
    this.snapshotLoaded = false,
    this.lastError,
  });

  final bool pythonStarted;
  final bool initialized;
  final bool snapshotLoaded;
  final String? lastError;
}
