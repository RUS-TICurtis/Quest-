import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DeviceContactsService {
  Future<bool> requestPermission() async {
    final status = await FlutterContacts.permissions.request(PermissionType.read);
    return status == PermissionStatus.granted || status == PermissionStatus.limited;
  }

  Future<List<Contact>> getContactsWithPhoneNumbers() async {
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
