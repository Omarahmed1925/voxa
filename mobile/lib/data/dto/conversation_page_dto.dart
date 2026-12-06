import 'package:voxa/data/dto/conversation_dto.dart';

/// Wire format of `ConversationPageResponse`. [items] is `null` when the
/// body has no list, or a list item is not an object.
class ConversationPageDto {
  final List<ConversationDto>? items;
  final int? page;
  final int? size;
  final bool? hasNext;

  const ConversationPageDto({this.items, this.page, this.size, this.hasNext});

  factory ConversationPageDto.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final page = json['page'];
    final size = json['size'];
    final hasNext = json['hasNext'];
    return ConversationPageDto(
      items:
          rawItems is List && rawItems.every((i) => i is Map<String, dynamic>)
          ? [
              for (final item in rawItems)
                ConversationDto.fromJson(item as Map<String, dynamic>),
            ]
          : null,
      page: page is int ? page : null,
      size: size is int ? size : null,
      hasNext: hasNext is bool ? hasNext : null,
    );
  }
}
