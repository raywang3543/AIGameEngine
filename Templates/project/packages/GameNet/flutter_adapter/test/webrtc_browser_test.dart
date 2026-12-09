@TestOn('browser')
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' show navigator;
import 'package:game_net/game_net.dart';
import 'package:game_net_flutter/game_net_flutter.dart';

void main() {
  test(
    'real Chrome DataChannel accepts early ICE and sends ordered traffic',
    () async {
      if (const bool.fromEnvironment('GAMENET_FAKE_MEDIA_FIXTURE')) {
        final media = await navigator.mediaDevices.getUserMedia({
          'audio': true,
        });
        addTearDown(() async {
          for (final track in media.getTracks()) {
            await track.stop();
          }
          await media.dispose();
        });
      }
      const factory = WebRtcPeerFactory();
      final ice = Completer<PeerSignal>();
      final offer = Completer<PeerSignal>();
      final answer = Completer<PeerSignal>();
      final lateHostIce = <PeerSignal>[], guestIce = <PeerSignal>[];
      final host = await factory.create(
        initiator: true,
        onSignal: (signal) {
          if (signal.kind == SignalKind.offer) {
            offer.complete(signal);
          } else if (!ice.isCompleted) {
            ice.complete(signal);
          } else {
            lateHostIce.add(signal);
          }
        },
      );
      addTearDown(host.close);
      final guest = await factory.create(
        initiator: false,
        onSignal: (signal) {
          if (signal.kind == SignalKind.answer) {
            answer.complete(signal);
          } else {
            guestIce.add(signal);
          }
        },
      );
      addTearDown(guest.close);
      await guest.receiveSignal(
        await ice.future.timeout(const Duration(seconds: 8)),
      );
      await guest.receiveSignal(await offer.future);
      await host.receiveSignal(await answer.future);
      // The first candidate may be IPv6 or a virtual interface. Deliver all
      // candidates, including ones gathered after the descriptions were exchanged.
      final deadline = Stopwatch()..start();
      await Future.wait([
        host.opened,
        guest.opened,
        () async {
          while (deadline.elapsed < const Duration(seconds: 2)) {
            for (final signal in [...lateHostIce]) {
              lateHostIce.remove(signal);
              await guest.receiveSignal(signal);
            }
            for (final signal in [...guestIce]) {
              guestIce.remove(signal);
              await host.receiveSignal(signal);
            }
            await Future<void>.delayed(const Duration(milliseconds: 15));
          }
        }(),
      ]).timeout(const Duration(seconds: 12));

      final from = await host.opened;
      final to = await guest.opened;
      final messages = to.messages.take(3).toList();
      for (var number = 1; number <= 3; number++) {
        await from.send('frame $number');
      }
      expect(await messages.timeout(const Duration(seconds: 4)), [
        'frame 1',
        'frame 2',
        'frame 3',
      ]);
      final candidates = await host.selectedCandidates();
      expect(candidates.local, 'host');
      expect(candidates.remote, anyOf('host', 'prflx'));
    },
    timeout: const Timeout(Duration(seconds: 25)),
  );
}
