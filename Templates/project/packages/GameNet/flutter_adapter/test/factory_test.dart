import 'package:flutter_test/flutter_test.dart';
import 'package:game_net/game_net.dart';
import 'package:game_net_flutter/game_net_flutter.dart';

void main() {
  test('the default peer factory uses local candidates for LAN play', () {
    const factory = WebRtcPeerFactory();
    expect(factory, isA<NetPeerFactory>());
    expect(factory.iceServers, isEmpty);
  });
}
