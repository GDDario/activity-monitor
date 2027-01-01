import 'dart:io';

const _firstPort = 20000;
const _rangeSize = 4;
const _rangeCount = 5000;

/// Prints four consecutive local ports that are free. The search starts at a
/// range derived from the checkout path, so a checkout tends to keep its ports.
Future<void> main(List<String> arguments) async {
  final start = _hash(arguments.single) % _rangeCount;
  for (var offset = 0; offset < _rangeCount; offset++) {
    final range = (start + offset) % _rangeCount;
    final ports = [
      for (var index = 0; index < _rangeSize; index++)
        _firstPort + range * _rangeSize + index,
    ];
    if (await _areFree(ports)) {
      stdout.write('${ports.join(' ')}\n');
      return;
    }
  }
  stderr.writeln('No free port range is available between 20000 and 39999.');
  exitCode = 1;
}

Future<bool> _areFree(List<int> ports) async {
  final listeners = <ServerSocket>[];
  try {
    for (final port in ports) {
      listeners.add(
        await ServerSocket.bind(InternetAddress.loopbackIPv4, port),
      );
    }
    return true;
  } on SocketException {
    return false;
  } finally {
    for (final listener in listeners) {
      await listener.close();
    }
  }
}

/// FNV-1a. Unlike [String.hashCode], it is the same in every Dart version.
int _hash(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash;
}
