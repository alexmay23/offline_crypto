abstract class MapEncoder<T> {
  Map<String, dynamic> toMap(T value);
}

abstract class MapDecoder<T> {
  T fromMap(Map<String, dynamic> map);
}

abstract class MapCoder<T> implements MapEncoder<T>, MapDecoder<T> {}

abstract class MapEncodable {
  Map<String, dynamic> toMap();
}

extension MapDecoderExtension<T> on MapDecoder<T> {
  T? decode(dynamic value) {
    if (value == null) {
      return null;
    }
    final map = Map<String, dynamic>.from(value);
    return fromMap(map);
  }

  List<T>? decodeList(dynamic value) {
    if (value == null) {
      return null;
    }
    final listOfMaps = List<Map>.from(value).map(Map<String, dynamic>.from);
    return listOfMaps.map(decode).whereType<T>().toList();
  }
}

extension MapEncoderExtension<T> on MapEncoder<T> {
  List<Map<String, dynamic>> encodeList(List<T> value) {
    return value.map((e) => toMap(e)).toList();
  }
}
