import 'package:voxa/data/dto/message_dto.dart';

/// Wire format of `MessagePageResponse`.
class MessagePageDto {
  final List<MessageDto>? items;
  final bool? hasMore;

  const MessagePageDto({this.items, this.hasMore});

  factory MessagePageDto.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final hasMore = json['hasMore'];
    return MessagePageDto(
      items:
          rawItems is List && rawItems.every((i) => i is Map<String, dynamic>)
          ? [
              for (final item in rawItems)
                MessageDto.fromJson(item as Map<String, dynamic>),
            ]
          : null,
      hasMore: hasMore is bool ? hasMore : null,
    );
  }
}
