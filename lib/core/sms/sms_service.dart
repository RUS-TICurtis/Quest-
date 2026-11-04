import 'package:flutter/foundation.dart';
import 'package:telephony/telephony.dart';

class SmsService {
  final Telephony _telephony = Telephony.instance;

  Future<bool> requestPermissions() async {
    final bool? permissionsGranted = await _telephony.requestPhoneAndSmsPermissions;
    return permissionsGranted ?? false;
  }

  Future<bool> isSmsCapable() async {
    final bool? isCapable = await _telephony.isSmsCapable;
    return isCapable ?? false;
  }

  Future<void> sendSingleSms({
    required String recipient,
    required String message,
    void Function(SendStatus status)? onSendStatus,
  }) async {
    try {
      await _telephony.sendSms(
        to: recipient,
        message: message,
        statusListener: onSendStatus,
      );
    } catch (e) {
      debugPrint('Failed to send SMS to $recipient: $e');
      rethrow;
    }
  }

  Future<List<String>> sendGroupSms({
    required List<String> recipients,
    required String message,
  }) async {
    final failedRecipients = <String>[];
    for (final recipient in recipients) {
      try {
        await _telephony.sendSms(
          to: recipient.trim(),
          message: message,
        );
      } catch (e) {
        debugPrint('Failed sending group SMS to $recipient: $e');
        failedRecipients.add(recipient);
      }
    }
    return failedRecipients;
  }

  Future<List<SmsMessage>> getInboxMessages() async {
    try {
      return await _telephony.getInboxSms(
        columns: [
          SmsColumn.ID,
          SmsColumn.ADDRESS,
          SmsColumn.BODY,
          SmsColumn.DATE,
          SmsColumn.READ,
        ],
        sortOrder: [OrderBy(SmsColumn.DATE, sort: Sort.DESC)],
      );
    } catch (e) {
      debugPrint('Error retrieving inbox messages: $e');
      return [];
    }
  }

  void listenIncomingSms({
    required MessageHandler onNewMessage,
    MessageHandler? onBackgroundMessage,
  }) {
    _telephony.listenIncomingSms(
      onNewMessage: onNewMessage,
      onBackgroundMessage: onBackgroundMessage,
    );
  }
}

