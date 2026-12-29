/// Turns what someone typed into a server address, or explains the problem.
///
/// Plain HTTP is accepted only for a server on the same machine or local
/// network. Anywhere else, passwords would cross the internet unprotected.
abstract final class ServerAddress {
  static final _host = RegExp(r'^[A-Za-z0-9.-]+$');

  static ({Uri? uri, String? problem}) parse(String input) {
    var text = input.trim();
    if (text.isEmpty) return (uri: null, problem: 'Enter a server address');
    if (!text.contains('://')) {
      final host = Uri.tryParse('http://$text')?.host ?? '';
      text = '${isLocal(host) ? 'http' : 'https'}://$text';
    }
    final uri = Uri.tryParse(text);
    if (uri == null ||
        uri.host.isEmpty ||
        !_host.hasMatch(uri.host) ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return (uri: null, problem: 'That does not look like an address');
    }
    if (uri.scheme == 'http' && !isLocal(uri.host)) {
      return (
        uri: null,
        problem: 'Use https:// for a server outside your network',
      );
    }
    return (
      uri: Uri(
        scheme: uri.scheme,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
      ),
      problem: null,
    );
  }

  static bool isLocal(String host) {
    if (host == 'localhost' || host.endsWith('.local')) return true;
    final parts = host.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null || p < 0 || p > 255)) {
      return false;
    }
    return switch (parts) {
      [127, ...] || [10, ...] || [192, 168, ...] => true,
      [172, final int second, ...] => second >= 16 && second <= 31,
      _ => false,
    };
  }
}
