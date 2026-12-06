import 'dart:async';

/// "The session has ended" signal from the data layer (the auth interceptor,
/// after a refresh was rejected) to the app-wide auth state, which then routes
/// to Login. Carries no data.
class SessionEvents {
  final StreamController<void> _controller = StreamController<void>.broadcast();

  Stream<void> get sessionEnded => _controller.stream;

  void emitSessionEnded() {
    if (!_controller.isClosed) _controller.add(null);
  }

  Future<void> dispose() => _controller.close();
}
