import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../protocol.dart';
import '../transport.dart';
import 'messages.dart';

/// Owns the HTTP client. Use one instance per session.
final class SignalingClient {
  SignalingClient(
    Uri base, {
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
  }) : _base = base,
       _client = client ?? http.Client() {
    if (!['http', 'https'].contains(base.scheme) ||
        base.host.isEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        base.userInfo.isNotEmpty) {
      throw ArgumentError.value(base, 'base', 'Expected an HTTP signaling URL');
    }
  }

  final Uri _base;
  final http.Client _client;
  final Duration timeout;
  bool _closed = false;

  Future<RoomMembership> createRoom(RoomSpec spec, {String? requestId}) async =>
      RoomMembership.fromJson(
        await _request(
          'POST',
          ['rooms'],
          body: {
            'spec': spec.toJson(),
            'requestId': requestId ?? newCredential(),
          },
        ),
      );

  Future<RoomMembership> joinRoom(
    String roomId, {
    RoomMembership? resume,
    String? requestId,
  }) async => RoomMembership.fromJson(
    await _request(
      'POST',
      ['rooms', readId(roomId, 'room ID'), 'join'],
      body: {'requestId': requestId ?? newCredential()},
      credential: resume,
    ),
  );

  Future<void> sendSignal(
    RoomMembership from,
    String peerId,
    int generation,
    PeerSignal signal,
  ) async {
    await _request(
      'POST',
      ['rooms', from.roomId, 'signals'],
      body: {
        'peerId': peerId,
        'generation': generation,
        'signal': signal.toJson(),
      },
      credential: from,
    );
  }

  Future<List<SignalEvent>> readSignals(
    RoomMembership member,
    int cursor,
  ) async {
    final data = await _request(
      'GET',
      ['rooms', member.roomId, 'signals'],
      query: {'after': '$cursor'},
      credential: member,
    );
    final events = data['events'];
    if (events is! List) throw const FormatException('Invalid signal events');
    return events
        .map((event) => SignalEvent.fromJson(readObject(event)))
        .toList();
  }

  Future<void> renewRoom(RoomMembership host) async {
    await _request('POST', [
      'rooms',
      host.roomId,
      'heartbeat',
    ], credential: host);
  }

  Future<void> leaveRoom(
    RoomMembership member, {
    String? guestId,
    int? generation,
  }) async {
    await _request(
      'DELETE',
      ['rooms', member.roomId, 'members', guestId ?? member.memberId],
      query: generation == null ? null : {'generation': '$generation'},
      credential: member,
    );
  }

  Future<void> closeRoom(RoomMembership host) async {
    await _request('DELETE', ['rooms', host.roomId], credential: host);
  }

  Future<JsonObject> _request(
    String method,
    List<String> path, {
    JsonObject? body,
    Map<String, String>? query,
    RoomMembership? credential,
  }) async {
    if (_closed) throw const SignalingException(0, 'Signaling client closed');
    final uri = _base.replace(
      pathSegments: [
        ..._base.pathSegments.where((segment) => segment.isNotEmpty),
        ...path,
      ],
      queryParameters: query,
    );
    final request = http.Request(method, uri)..followRedirects = false;
    request.headers['Accept'] = 'application/json';
    if (credential != null) {
      request.headers['Authorization'] = 'Bearer ${credential.credential}';
      request.headers['X-GameNet-Generation'] = '${credential.generation}';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } on TimeoutException {
      throw const SignalingException(0, 'Signaling request timed out');
    } on http.ClientException {
      throw const SignalingException(0, 'Signaling service unavailable');
    }
    Object? data;
    try {
      data = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw SignalingException(
        response.statusCode,
        'Unexpected signaling response',
      );
    }
    final result = readObject(data);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SignalingException(
        response.statusCode,
        result['error']?.toString() ?? 'Signaling request failed',
      );
    }
    return result;
  }

  void close() {
    _closed = true;
    _client.close();
  }
}
