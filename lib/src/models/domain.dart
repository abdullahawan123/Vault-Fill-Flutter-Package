/// Cleans up a domain so that equal sites compare as equal.
String normalizeVaultDomain(String value) {
  var text = value.trim().toLowerCase();
  String? scheme;
  final schemeEnd = text.indexOf('://');
  if (schemeEnd >= 0) {
    scheme = text.substring(0, schemeEnd);
    text = text.substring(schemeEnd + 3);
  }

  final pathStart = text.indexOf(RegExp(r'[/?#\\]'));
  if (pathStart >= 0) text = text.substring(0, pathStart);

  final at = text.lastIndexOf('@');
  if (at >= 0) text = text.substring(at + 1);

  var host = text;
  String? port;
  if (host.startsWith('[')) {
    final close = host.indexOf(']');
    if (close < 0) return '';
    final rest = host.substring(close + 1);
    host = host.substring(0, close + 1);
    if (rest.startsWith(':')) port = rest.substring(1);
  } else {
    final colon = host.lastIndexOf(':');
    if (colon >= 0) {
      port = host.substring(colon + 1);
      host = host.substring(0, colon);
    }
  }

  host = _decodeHost(host);
  if (host.isEmpty || host == '[]') return '';

  final portNumber = port == null || !RegExp(r'^\d{1,5}$').hasMatch(port)
      ? null
      : int.parse(port);
  if (portNumber == null || _isDefaultPort(scheme, portNumber)) return host;
  return '$host:$portNumber';
}

bool _isDefaultPort(String? scheme, int port) => switch (scheme) {
  'http' || 'ws' => port == 80,
  'https' || 'wss' => port == 443,
  _ => false,
};

String _decodeHost(String host) {
  var result = host;
  if (result.contains('%')) {
    try {
      result = Uri.decodeComponent(result);
    } on ArgumentError {
      return '';
    }
  }
  result = result.trim().toLowerCase();
  if (result.startsWith('www.')) result = result.substring(4);
  while (result.endsWith('.')) {
    result = result.substring(0, result.length - 1);
  }
  if (result.startsWith('[')) return result;
  return [
    for (final label in result.split('.'))
      label.startsWith('xn--')
          ? (_decodePunycode(label.substring(4)) ?? label)
          : label,
  ].join('.');
}

String? _decodePunycode(String input) {
  const base = 36;
  const tMin = 1;
  const tMax = 26;
  const skew = 38;
  const damp = 700;
  const maxCodePoint = 0x10FFFF;

  int adapt(int delta, int points, bool first) {
    var value = first ? delta ~/ damp : delta ~/ 2;
    value += value ~/ points;
    var k = 0;
    while (value > ((base - tMin) * tMax) ~/ 2) {
      value ~/= base - tMin;
      k += base;
    }
    return k + (base - tMin + 1) * value ~/ (value + skew);
  }

  int digitOf(int unit) {
    if (unit >= 0x30 && unit <= 0x39) return unit - 22;
    if (unit >= 0x61 && unit <= 0x7A) return unit - 0x61;
    if (unit >= 0x41 && unit <= 0x5A) return unit - 0x41;
    return -1;
  }

  final output = <int>[];
  final delimiter = input.lastIndexOf('-');
  if (delimiter > 0) {
    for (final unit in input.substring(0, delimiter).codeUnits) {
      if (unit >= 0x80) return null;
      output.add(unit);
    }
  }
  var position = delimiter >= 0 ? delimiter + 1 : 0;
  var n = 128;
  var i = 0;
  var bias = 72;

  while (position < input.length) {
    final oldI = i;
    var weight = 1;
    for (var k = base; ; k += base) {
      if (position >= input.length) return null;
      final digit = digitOf(input.codeUnitAt(position++));
      if (digit < 0) return null;
      i += digit * weight;
      if (i > maxCodePoint * (output.length + 1)) return null;
      final threshold = k <= bias
          ? tMin
          : k >= bias + tMax
          ? tMax
          : k - bias;
      if (digit < threshold) break;
      weight *= base - threshold;
    }
    bias = adapt(i - oldI, output.length + 1, oldI == 0);
    n += i ~/ (output.length + 1);
    i %= output.length + 1;
    if (n > maxCodePoint) return null;
    output.insert(i, n);
    i++;
  }
  if (output.isEmpty) return null;
  return String.fromCharCodes(output);
}

/// Throws an [ArgumentError] unless a login can be saved.
///
/// The password value is never included in the error.
void checkVaultLogin({
  required String domain,
  required String username,
  required String password,
}) {
  if (normalizeVaultDomain(domain).isEmpty) {
    throw ArgumentError.value(domain, 'domain', 'must name a site or app');
  }
  if (username.trim().isEmpty) {
    throw ArgumentError.value(username, 'username', 'must not be empty');
  }
  if (password.isEmpty) {
    throw ArgumentError('The password must not be empty.');
  }
}
