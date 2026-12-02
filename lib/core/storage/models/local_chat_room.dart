import 'package:hive/hive.dart';

class LocalChatRoom extends HiveObject {
  String roomId;
  String name;
  String lastMessageText;
  String lastMessageTime;
  int unreadCount;
  bool isAiCoach;
  String roomType; // 'dm', 'group', 'channel', 'community', 'event'

  LocalChatRoom({
    required this.roomId,
    required this.name,
    required this.lastMessageText,
    required this.lastMessageTime,
    required this.unreadCount,
    required this.isAiCoach,
    this.roomType = 'dm',
  });
}

class LocalChatRoomAdapter extends TypeAdapter<LocalChatRoom> {
  @override
  final int typeId = 1;

  @override
  LocalChatRoom read(BinaryReader reader) {
    final roomId = reader.readString();
    final name = reader.readString();
    final lastMessageText = reader.readString();
    final lastMessageTime = reader.readString();
    final unreadCount = reader.readInt();
    final isAiCoach = reader.readBool();
    final roomType = reader.availableBytes > 0 ? reader.readString() : 'dm';
    return LocalChatRoom(
      roomId: roomId,
      name: name,
      lastMessageText: lastMessageText,
      lastMessageTime: lastMessageTime,
      unreadCount: unreadCount,
      isAiCoach: isAiCoach,
      roomType: roomType,
    );
  }

  @override
  void write(BinaryWriter writer, LocalChatRoom obj) {
    writer.writeString(obj.roomId);
    writer.writeString(obj.name);
    writer.writeString(obj.lastMessageText);
    writer.writeString(obj.lastMessageTime);
    writer.writeInt(obj.unreadCount);
    writer.writeBool(obj.isAiCoach);
    writer.writeString(obj.roomType);
  }
}
