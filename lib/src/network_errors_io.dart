import 'dart:io';

/// Whether [error] is a low-level connection failure.
bool isSocketError(Object? error) => error is SocketException;

/// Whether [error] is a TLS / certificate failure.
bool isTlsError(Object? error) => error is TlsException;
