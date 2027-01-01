import 'package:waterflyiii/notifications/application/definitions/notification_definition_preset_factory.dart';
import 'package:waterflyiii/notifications/application/stores/notification_definition_store.dart';
import 'package:waterflyiii/notifications/domain/actions/notification_action.dart';
import 'package:waterflyiii/notifications/domain/actions/set_transaction_field_action.dart';
import 'package:waterflyiii/notifications/domain/definitions/notification_definition.dart';
import 'package:waterflyiii/notifications/domain/extractors/reg_exp_definition.dart';
import 'package:waterflyiii/notifications/domain/notification_id.dart';
import 'package:waterflyiii/notifications/domain/rules/notification_rule.dart';
import 'package:waterflyiii/notifications/domain/transactions/transaction_field.dart';
import 'package:waterflyiii/notifications/domain/value_sources/reg_exp_capture_value_source.dart';

/// Installs conservative starter definitions for common Chinese payment apps.
///
/// Definitions are only used when an application has no user configuration yet.
/// This keeps the first-run experience useful while preserving later edits.
class ChinaNotificationDefinitionSeed {
  const ChinaNotificationDefinitionSeed(this._store);

  final NotificationDefinitionStore _store;

  static const Map<String, String> _applications = <String, String>{
    'com.tencent.mm': '微信',
    'com.eg.android.AlipayGphone': '支付宝',
    'cmb.pb': '招商银行',
    'com.jingdong.app.mall': '京东',
    'com.sankuai.meituan': '美团',
    'com.icbc': '工商银行',
    'com.chinamworld.bocmbci': '中国银行',
    'com.chinamworld.main': '建设银行',
  };

  Future<void> ensureSeeded() async {
    final List<NotificationDefinition> definitions =
        List<NotificationDefinition>.of(await _store.load());
    bool changed = false;

    for (final MapEntry<String, String> entry in _applications.entries) {
      final int existingIndex = definitions.indexWhere(
        (NotificationDefinition definition) =>
            definition.applicationId == entry.key,
      );
      final NotificationDefinition preset = _create(entry.key, entry.value);
      if (existingIndex < 0) {
        definitions.add(preset);
        changed = true;
        continue;
      }

      final NotificationDefinition existing = definitions[existingIndex];
      if (existing.extractors.isEmpty &&
          existing.rules.isEmpty &&
          existing.sharedActions.isEmpty) {
        definitions[existingIndex] = preset.copyWith(
          id: existing.id,
          createdAt: existing.createdAt ?? preset.createdAt,
        );
        changed = true;
      }
    }

    if (changed) await _store.save(definitions);
  }

  NotificationDefinition _create(String applicationId, String name) {
    const NotificationDefinitionPresetFactory factory =
        NotificationDefinitionPresetFactory();
    final List<RegExpDefinition> extractors =
        factory.advancedDefaultExtractors();
    final RegExpDefinition merchant =
        RegExpDefinition.createCustomRegExpDefinition(
      'Merchant',
      r'(?:给|向|商户[：:]?|收款方[：:]?|消费商户[：:]?)\s*(?<merchant>[^，,。；;\n]{2,40})',
      description:
          'Extracts a merchant name from common Chinese payment notifications.',
    );
    extractors.add(merchant);

    final NotificationRule standard = factory.standardTransactionRule(
      extractors,
      includeNotificationText: true,
    );
    final NotificationRule rule = standard.copyWith(
      actions: <NotificationAction>[
        ...standard.actions.whereType<SetTransactionFieldAction>(),
        SetTransactionFieldAction(
          target: TransactionField.title,
          valueSource: RegExpCaptureValueSource(
            extractorId: merchant.id,
            captureName: 'merchant',
          ),
        ),
      ],
    );

    return NotificationDefinition(
      id: newNotificationId(),
      applicationId: applicationId,
      name: name,
      extractors: extractors,
      rules: <NotificationRule>[rule],
      sampleTitle: '支付成功',
      sampleBody: '向星巴克消费 ¥ 25.00',
      createdAt: DateTime.now(),
      extractorMode: NotificationExtractorMode.advanced,
    );
  }
}
