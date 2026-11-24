import 'package:flutter/foundation.dart';
import 'package:telephony/telephony.dart';
import 'package:url_launcher/url_launcher.dart';

class SmsService {
  final Telephony _telephony = Telephony.instance;

  static String cleanPhoneNumber(String phone) {
    final hasPlus = phone.trim().startsWith('+');
    final digitsOnly = phone.replaceAll(RegExp(r'[^\d]'), '');
    return hasPlus ? '+$digitsOnly' : digitsOnly;
  }

  Future<bool> requestPermissions() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final bool? smsGranted = await _telephony.requestSmsPermissions;
      if (smsGranted == true) return true;
      final bool? phoneAndSmsGranted = await _telephony.requestPhoneAndSmsPermissions;
      return phoneAndSmsGranted ?? false;
    } catch (e) {
      debugPrint('SmsService requestPermissions error: $e');
      return false;
    }
  }

  Future<bool> isSmsCapable() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final bool? isCapable = await _telephony.isSmsCapable;
      return isCapable ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Sends an SMS directly in the background using the device's cellular radio.
  ///
  /// Automatically verifies and requests the Android SEND_SMS permission.
  /// If restricted by Android OS, falls back to the native SMS intent composer so messages are never lost.
  Future<bool> sendSingleSms({
    required String recipient,
    required String message,
    void Function(SendStatus status)? onSendStatus,
    bool allowExternalAppFallback = true,
  }) async {
    final target = cleanPhoneNumber(recipient);
    final phoneToUse = target.isNotEmpty ? target : recipient.trim();
    if (phoneToUse.isEmpty) return false;

    // Desktop & non-cellular fallback
    if (defaultTargetPlatform != TargetPlatform.android) {
      if (allowExternalAppFallback) {
        return _launchNativeSmsApp(phoneToUse, message);
      }
      return false;
    }

    // 1. Proactively verify and request runtime SMS permissions
    bool hasPermission = false;
    try {
      hasPermission = await requestPermissions();
    } catch (permErr) {
      debugPrint('[SmsService] Permission check error: $permErr');
    }

    if (!hasPermission) {
      debugPrint('[SmsService] SMS permission not granted.');
      if (allowExternalAppFallback) {
        return _launchNativeSmsApp(phoneToUse, message);
      }
      return false;
    }

    // 2. Direct background SMS attempt without leaving the app
    try {
      await _telephony.sendSms(
        to: phoneToUse,
        message: message,
        statusListener: onSendStatus,
      );
      debugPrint('[SmsService] Direct in-app SMS successfully dispatched to $phoneToUse');
      return true;
    } catch (e) {
      debugPrint('[SmsService] Direct background SMS send error: $e');
      if (allowExternalAppFallback) {
        return _launchNativeSmsApp(phoneToUse, message);
      }
      return false;
    }
  }

  Future<bool> _launchNativeSmsApp(String phone, String message) async {
    try {
      final uri = Uri(
        scheme: 'sms',
        path: phone,
        queryParameters: <String, String>{
          'body': message,
        },
      );
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return true;
      } else {
        final rawUri = Uri.parse('sms:$phone?body=${Uri.encodeComponent(message)}');
        if (await canLaunchUrl(rawUri)) {
          await launchUrl(rawUri, mode: LaunchMode.externalApplication);
          return true;
        }
      }
    } catch (intentErr) {
      debugPrint('[SmsService] Native SMS Intent launcher error: $intentErr');
    }
    return false;
  }

  Future<List<String>> sendGroupSms({
    required List<String> recipients,
    required String message,
  }) async {
    final failedRecipients = <String>[];
    for (final recipient in recipients) {
      final success = await sendSingleSms(
        recipient: recipient,
        message: message,
      );
      if (!success) {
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
        sortOrder: [
          OrderBy(SmsColumn.DATE, sort: Sort.DESC),
        ],
      );
    } catch (e) {
      debugPrint('SmsService getInboxMessages error: $e');
      return [];
    }
  }

  Future<List<SmsMessage>> getThreadMessages(String address) async {
    try {
      final clean = cleanPhoneNumber(address);
      return await _telephony.getInboxSms(
        columns: [
          SmsColumn.ID,
          SmsColumn.ADDRESS,
          SmsColumn.BODY,
          SmsColumn.DATE,
          SmsColumn.READ,
        ],
        filter: SmsFilter.where(SmsColumn.ADDRESS).equals(clean),
        sortOrder: [
          OrderBy(SmsColumn.DATE, sort: Sort.ASC),
        ],
      );
    } catch (e) {
      debugPrint('SmsService getThreadMessages error: $e');
      return [];
    }
  }
}
