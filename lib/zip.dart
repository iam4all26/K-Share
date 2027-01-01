import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Streams a zip without compression or temporary files.
/// [entries] are (file path, name inside the zip, size). Limit: 4 GB, 65535 files.
int zipLength(List<(String, String, int)> entries) => entries.fold(
    22, (a, e) => a + 92 + 2 * utf8.encode(e.$2).length + e.$3);

final _table = Uint32List.fromList([
  for (var n = 0; n < 256; n++)
    Iterable<int>.generate(8).fold(n, (c, _) => c.isOdd ? 0xEDB88320 ^ (c >> 1) : c >> 1)
]);

/// Little-endian fields: a list of (value, byte count).
List<int> _fields(List<(int, int)> values) => [
      for (final (v, bytes) in values)
        for (var i = 0; i < bytes; i++) (v >> (8 * i)) & 0xFF
    ];

Stream<List<int>> zipStream(List<(String, String, int)> entries) async* {
  final central = <int>[];
  var offset = 0;
  for (final (path, inside, size) in entries) {
    final name = utf8.encode(inside);
    // version, flags (sizes follow the data, UTF-8), stored, time, date
    const common = [(20, 2), (0x0808, 2), (0, 2), (0, 2), (0x21, 2)];
    yield [
      ..._fields([(0x04034b50, 4), ...common, (0, 4), (0, 4), (0, 4), (name.length, 2), (0, 2)]),
      ...name
    ];
    var crc = 0xFFFFFFFF;
    var read = 0;
    await for (final chunk in File(path).openRead(0, size)) {
      for (final b in chunk) {
        crc = _table[(crc ^ b) & 0xFF] ^ (crc >> 8);
      }
      read += chunk.length;
      yield chunk;
    }
    if (read != size) throw FileSystemException('File changed while zipping', path);
    crc ^= 0xFFFFFFFF;
    yield _fields([(0x08074b50, 4), (crc, 4), (size, 4), (size, 4)]);
    central
      ..addAll(_fields([
        (0x02014b50, 4), (20, 2), ...common, (crc, 4), (size, 4), (size, 4),
        (name.length, 2), (0, 2), (0, 2), (0, 2), (0, 2), (0, 4), (offset, 4)
      ]))
      ..addAll(name);
    offset += 30 + name.length + size + 16;
  }
  yield central;
  yield _fields([
    (0x06054b50, 4), (0, 2), (0, 2), (entries.length, 2), (entries.length, 2),
    (central.length, 4), (offset, 4), (0, 2)
  ]);
}
