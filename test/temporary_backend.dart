import 'package:pklify/local_backend.dart';

// Only used with isolated test databases. Reuse the same values on reopen.
class TemporaryBackend extends LocalBackend {
  TemporaryBackend({required super.open, super.clock});
  static final _values = <String, String>{};
  static String passwordFor(String role) =>
      _values.putIfAbsent(role, () => LocalBackend().random());

  @override
  LocalJson user(
    int id,
    String name,
    String role,
    String identity,
    String pw,
  ) => super.user(id, name, role, identity, id <= 3 ? passwordFor(role) : pw);
}
