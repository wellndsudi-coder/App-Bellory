// Temporary debug instrumentation for session 4f1022. Do not commit.
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

const String _kSessionId = '4f1022';
const String _kIngestUrl =
    'http://127.0.0.1:7453/ingest/5e10aa81-896a-4800-b336-48524d8c1aea';

void agentDebugLog({
  required String location,
  required String message,
  Map<String, dynamic>? data,
  required String hypothesisId,
  String runId = 'run1',
}) {
  final payload = <String, dynamic>{
    'sessionId': _kSessionId,
    'runId': runId,
    'hypothesisId': hypothesisId,
    'location': location,
    'message': message,
    'timestamp': DateTime.now().millisecondsSinceEpoch,
    if (data != null) 'data': data,
  };
  if (kIsWeb) {
    Dio()
        .post(
          _kIngestUrl,
          data: payload,
          options: Options(
            headers: {
              'Content-Type': 'application/json',
              'X-Debug-Session-Id': _kSessionId,
            },
          ),
        )
        .catchError((_) => Future.value(Response(requestOptions: RequestOptions(path: _kIngestUrl))));
  }
}
