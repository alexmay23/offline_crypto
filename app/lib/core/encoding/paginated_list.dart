import 'package:app_template/core/encoding/map_coding.dart';

class PaginatedList<T> {
  final List<T> items;
  final bool hasMore;
  final int total;

  const PaginatedList({
    required this.items,
    required this.hasMore,
    required this.total,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PaginatedList &&
          runtimeType == other.runtimeType &&
          items == other.items &&
          hasMore == other.hasMore);

  @override
  int get hashCode => items.hashCode ^ hasMore.hashCode;

  @override
  String toString() {
    return 'PaginatedList{ items: $items, hasMore: $hasMore, total: $total}';
  }

  PaginatedList<T> copyWith({List<T>? items, bool? hasMore, int? total}) {
    return PaginatedList<T>(
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      total: total ?? this.total,
    );
  }
}

class PaginatedListCoder<T> implements MapCoder<PaginatedList<T>> {
  static const String kItems = 'items';
  static const String kHasMore = 'has_more';
  static const String kTotal = 'total';

  final MapCoder<T> internalCoder;

  const PaginatedListCoder(this.internalCoder);

  @override
  PaginatedList<T> fromMap(Map<String, dynamic> map) {
    return PaginatedList(
      items: internalCoder.decodeList(map[kItems]) ?? [],
      hasMore: map[kHasMore] as bool? ?? false,
      total: map[kTotal] as int? ?? 0,
    );
  }

  @override
  Map<String, dynamic> toMap(PaginatedList<T> value) {
    return {
      kItems: internalCoder.encodeList(value.items),
      kHasMore: value.hasMore,
      kTotal: value.total,
    };
  }
}
