/// A four-letter code that *is* the host's address, so joining works even on
/// Wi-Fi that blocks automatic discovery.
///
/// Phones on one network share the first half of their IPv4 address. The code
/// packs the second half (16 bits) and which of 16 ports the host is on
/// (4 bits) into four base-32 letters.
abstract final class RoomCode {
  static const firstPort = 47310;
  static const portCount = 16;
  static const length = 4;

  // Crockford base 32: no I, L, O or U, and typing them still works.
  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// Mixes the bits so neighbouring addresses don't get lookalike codes.
  static const _mask = 0x9D3A7;

  static String encode(String address, int port) {
    final parts = address.split('.').map(int.parse).toList();
    final slot = port - firstPort;
    if (parts.length != 4 || slot < 0 || slot >= portCount) {
      throw ArgumentError('Cannot make a code for $address:$port');
    }
    final value = (parts[3] << 12 | parts[2] << 4 | slot) ^ _mask;
    return [
      for (var shift = 15; shift >= 0; shift -= 5)
        _alphabet[value >> shift & 31],
    ].join();
  }

  /// The host's address as seen from [myAddress], or null if [code] is not a
  /// room code.
  static ({String address, int port})? decode(String code, String myAddress) {
    final clean = normalize(code);
    if (clean.length != length) return null;
    var value = 0;
    for (final ch in clean.split('')) {
      final digit = _alphabet.indexOf(ch);
      if (digit < 0) return null;
      value = value << 5 | digit;
    }
    value ^= _mask;
    final network = myAddress.split('.').take(2).join('.');
    return (
      address: '$network.${value >> 4 & 255}.${value >> 12}',
      port: firstPort + (value & 15),
    );
  }

  /// Fixes case, spaces and lookalike letters.
  static String normalize(String input) => input
      .toUpperCase()
      .replaceAll(RegExp('[^0-9A-Z]'), '')
      .replaceAll('O', '0')
      .replaceAll(RegExp('[IL]'), '1');
}
