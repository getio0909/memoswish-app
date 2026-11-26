import 'diagnostic_report.dart';

abstract interface class DiagnosticTransport {
  Future<void> send(DiagnosticReport report);
  void cancel();
}
