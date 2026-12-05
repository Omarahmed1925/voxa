/// Liveness information reported by the Voxa backend.
class BackendHealth {
  final String status;
  final String version;
  final DateTime time;

  const BackendHealth({
    required this.status,
    required this.version,
    required this.time,
  });
}
