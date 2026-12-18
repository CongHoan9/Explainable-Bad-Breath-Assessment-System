import 'dart:io';
import 'dart:typed_data';

/// Lưu mặt nạ PNG 8 bit, mỗi điểm ảnh giữ nguyên mã lớp.
class MaskPngWriter {
  const MaskPngWriter._();

  static final Uint32List _crcTable = _buildCrcTable();

  static Uint32List _buildCrcTable() {
    final table = Uint32List(256);
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = ((c & 1) != 0) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
      }
      table[n] = c;
    }
    return table;
  }

  // PNG tính CRC trên tên khối và dữ liệu, bỏ qua trường độ dài.
  static int _crc32(Uint8List typeBytes, Uint8List data) {
    var crc = 0xFFFFFFFF;
    for (var i = 0; i < typeBytes.length; i++) {
      crc = _crcTable[(crc ^ typeBytes[i]) & 0xFF] ^ (crc >>> 8);
    }
    for (var i = 0; i < data.length; i++) {
      crc = _crcTable[(crc ^ data[i]) & 0xFF] ^ (crc >>> 8);
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  static Uint8List encode(int width, int height, Uint8List values) {
    if (width <= 0 || height <= 0 || width * height != values.length) {
      throw ArgumentError(
        'MaskPngWriter dimension mismatch: ${width}x$height vs ${values.length}',
      );
    }

    final out = BytesBuilder(copy: false);
    out.add(const <int>[137, 80, 78, 71, 13, 10, 26, 10]);

    void writeChunk(String type, Uint8List payload) {
      final typeBytes = Uint8List.fromList(type.codeUnits);
      final header = ByteData(4)..setUint32(0, payload.length, Endian.big);
      final crc = ByteData(4)
        ..setUint32(0, _crc32(typeBytes, payload), Endian.big);
      out.add(header.buffer.asUint8List());
      out.add(typeBytes);
      out.add(payload);
      out.add(crc.buffer.asUint8List());
    }

    final ihdr = ByteData(13)
      ..setUint32(0, width, Endian.big)
      ..setUint32(4, height, Endian.big)
      ..setUint8(8, 8) // bit depth
      ..setUint8(9, 0) // grayscale
      ..setUint8(10, 0)
      ..setUint8(11, 0)
      ..setUint8(12, 0);
    writeChunk('IHDR', ihdr.buffer.asUint8List());

    // Mỗi hàng có thêm một byte đầu để chỉ kiểu lọc PNG.
    final rawScanlines = Uint8List(height * (width + 1));
    for (var y = 0; y < height; y++) {
      final dst = y * (width + 1);
      rawScanlines[dst] = 0; // filter type None
      rawScanlines.setRange(dst + 1, dst + 1 + width, values, y * width);
    }
    final compressed = Uint8List.fromList(zlib.encode(rawScanlines));
    writeChunk('IDAT', compressed);
    writeChunk('IEND', Uint8List(0));
    return out.takeBytes();
  }
}
