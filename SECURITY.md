# Security

Do not post credentials, personal databases, exported backups or sync passphrases in public issues.
Use GitHub private vulnerability reporting on `zhansuu/PerDay` when enabled, or contact the repository owner privately before publishing exploitable details.

Credentials are stored in operating-system secure storage.
Remote business data uses authenticated client-side encryption and a separate sync passphrase.
TLS certificate verification remains enabled. HTTP requires explicit user opt-in.

Local SQLite and exported CSV/JSON files are not encrypted by the application.
Use device encryption and filesystem access controls for local data.
The browser preview uses browser-origin storage and is subject to browser security and CORS restrictions.