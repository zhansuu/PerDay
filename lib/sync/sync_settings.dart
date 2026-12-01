/// Connection settings remain local; never upload or log this object.
class SyncSettings {
  const SyncSettings({
    required this.serverUrl,
    required this.username,
    required this.password,
    required this.passphrase,
    this.allowInsecure = false,
    this.autoSync = true,
  });

  final String serverUrl;
  final String username;
  final String password;
  final String passphrase;
  final bool allowInsecure;
  final bool autoSync;

  Map<String, dynamic> toJson() => {
    'serverUrl': serverUrl,
    'username': username,
    'password': password,
    'passphrase': passphrase,
    'allowInsecure': allowInsecure,
    'autoSync': autoSync,
  };

  factory SyncSettings.fromJson(Map<String, dynamic> json) {
    String text(String key) => json[key] is String ? json[key] as String : '';
    return SyncSettings(
      serverUrl: text('serverUrl'),
      username: text('username'),
      password: text('password'),
      passphrase: text('passphrase'),
      allowInsecure: json['allowInsecure'] == true,
      autoSync: json['autoSync'] != false,
    );
  }

  SyncSettings copyWith({
    String? serverUrl,
    String? username,
    String? password,
    String? passphrase,
    bool? allowInsecure,
    bool? autoSync,
  }) => SyncSettings(
    serverUrl: serverUrl ?? this.serverUrl,
    username: username ?? this.username,
    password: password ?? this.password,
    passphrase: passphrase ?? this.passphrase,
    allowInsecure: allowInsecure ?? this.allowInsecure,
    autoSync: autoSync ?? this.autoSync,
  );
}
