import 'package:web/web.dart' as web;

String _key(String apiUrl) => 'lenlab.admin.access_token:$apiUrl';

String? readAdminSessionToken(String apiUrl) {
  try {
    return web.window.sessionStorage.getItem(_key(apiUrl));
  } catch (_) {
    // Browser policies can disable storage. Sign-in still works in memory.
    return null;
  }
}

void writeAdminSessionToken(String apiUrl, String? token) {
  try {
    final storage = web.window.sessionStorage;
    if (token == null) {
      storage.removeItem(_key(apiUrl));
    } else {
      storage.setItem(_key(apiUrl), token);
    }
  } catch (_) {
    // Browser policies can disable storage. Sign-in still works in memory.
  }
}
