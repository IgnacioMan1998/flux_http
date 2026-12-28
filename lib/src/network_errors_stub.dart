/// Web fallback: `dart:io` exceptions do not exist on this platform.
bool isSocketError(Object? error) => false;

/// Web fallback: TLS errors are handled by the browser.
bool isTlsError(Object? error) => false;
