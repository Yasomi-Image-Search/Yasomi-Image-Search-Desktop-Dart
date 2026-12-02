import 'rust/api/accounts.dart' as native;

/// Desktop credentials use the engine's OS-native vault implementation.
class CredentialStore {
  const CredentialStore();
  String _account(String key) => key.startsWith('pinterest:')
      ? key.substring(10)
      : throw StateError('Invalid credential namespace');
  Future<String?> read({required String key}) =>
      native.vaultRead(account: _account(key));
  Future<void> write({required String key, required String value}) =>
      native.vaultWrite(account: _account(key), secret: value);
  Future<void> delete({required String key}) =>
      native.vaultDelete(account: _account(key));
}
