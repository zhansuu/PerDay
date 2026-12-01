# Contributing

PerDay welcomes focused fixes and improvements. Discuss synchronization protocol changes before implementation.
Use Flutter 3.44+ and Dart 3.12+, `flutter pub get`, and `dart run sqflite_common_ffi_web:setup` for browser preview.

Before submitting:

```sh
dart format lib test
flutter analyze
flutter test
```

## Code conventions

- Separate date-only billing values from UTC synchronization timestamps.
- Store money as integer minor currency units. Format integers without losing precision.
- UI calls the controller; transactions and synchronization belong in their modules.
- Never log credentials, sync passphrases, decrypted records or authenticated HTTP responses.
- Validate entire imports before writing and retain transaction rollback behavior.
- Keep deletion tombstones and remote batches until safe compaction is separately designed.
- Keep offline use available; bound network requests and use understandable errors.
- Test behavioral changes through public module interfaces.

Describe the problem, resulting behavior and validation in pull requests.