import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:telephony/telephony.dart';
import 'package:quest/core/sms/sms_service.dart';

final smsServiceProvider = Provider<SmsService>((ref) {
  return SmsService();
});

class SmsInboxNotifier extends AsyncNotifier<List<SmsMessage>> {
  late SmsService _service;

  @override
  Future<List<SmsMessage>> build() async {
    _service = ref.watch(smsServiceProvider);
    return _service.getInboxMessages();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => _service.getInboxMessages());
  }

  Future<void> sendSms({required String recipient, required String message}) async {
    await _service.sendSingleSms(recipient: recipient, message: message);
    await refresh();
  }

  Future<List<String>> sendGroupSms({
    required List<String> recipients,
    required String message,
  }) async {
    final failed = await _service.sendGroupSms(recipients: recipients, message: message);
    await refresh();
    return failed;
  }
}

final smsInboxProvider = AsyncNotifierProvider<SmsInboxNotifier, List<SmsMessage>>(() {
  return SmsInboxNotifier();
});

