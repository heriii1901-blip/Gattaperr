/// Cache sederhana di memori: panggilan yang sama (mis. buka detail anime lagi)
/// nggak nembak API dua kali. Kalau gagal, cache-nya dibuang supaya bisa dicoba ulang.
final Map<String, Future<dynamic>> _store = {};

Future<T> cached<T>(String key, Future<T> Function() fn) {
  final hit = _store[key];
  if (hit != null) return hit as Future<T>;
  final p = () async {
    try {
      return await fn();
    } catch (_) {
      _store.remove(key);
      rethrow;
    }
  }();
  _store[key] = p;
  return p;
}
