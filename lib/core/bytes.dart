import 'dart:typed_data';

Uint8List unhex(String s) => Uint8List.fromList([for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);

String hex(List<int> b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

/// Big-endian number of [n] bytes.
int be(List<int> b, int at, int n) {
  var v = 0;
  for (var i = 0; i < n; i++) {
    v = v << 8 | b[at + i];
  }
  return v;
}

int le(List<int> b, int at, int n) {
  var v = 0;
  for (var i = n - 1; i >= 0; i--) {
    v = v << 8 | b[at + i];
  }
  return v;
}

/// [count] bits from bit [at], counted from the highest bit of the first byte.
int bits(List<int> b, int at, int count) {
  var v = 0;
  for (var i = at; i < at + count; i++) {
    v = v << 1 | (b[i >> 3] >> (7 - (i & 7)) & 1);
  }
  return v;
}

int signed(int v, int width) => v >= 1 << (width - 1) ? v - (1 << width) : v;

String pairs(String hex, [String gap = ':']) => [for (var i = 0; i + 1 < hex.length; i += 2) hex.substring(i, i + 2).toUpperCase()].join(gap);
