import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DeviceContactsService {
  Future<bool> requestPermission() async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) {
      return false;
    }
    try {
      final status = await FlutterContacts.permissions.request(PermissionType.read);
      return status == PermissionStatus.granted || status == PermissionStatus.limited;
    } catch (e) {
      debugPrint('Contacts permission request error: $e');
      return false;
    }
  }

  Future<List<Contact>> getContactsWithPhoneNumbers() async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) {
      return [];
    }
    try {
      final isGranted = await requestPermission();
      if (!isGranted) return [];

      return await FlutterContacts.getAll(
        properties: {ContactProperty.phone, ContactProperty.name},
      );
    } catch (e) {
      debugPrint('Failed to load contacts: $e');
      return [];
    }
  }
}

final deviceContactsServiceProvider = Provider<DeviceContactsService>((ref) {
  return DeviceContactsService();
});

final deviceContactsProvider = FutureProvider<List<Contact>>((ref) async {
  final service = ref.watch(deviceContactsServiceProvider);
  return await service.getContactsWithPhoneNumbers();
});
