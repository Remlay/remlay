import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Peers model;
  late List<UpdateEvent> events;

  setUp(() {
    model = Peers(name: 'test', getInitPeers: null, loadEvent: 'load_test');
    addTearDown(model.dispose);
    events = [];
    model.addListener(() => events.add(model.event));
  });

  Future<void> update(String onlines, String offlines) async {
    await platformFFI.tryHandle({
      'name': 'callback_query_onlines',
      'onlines': onlines,
      'offlines': offlines,
    });
  }

  test('partial updates affect every matching row and ignore repeats',
      () async {
    model.peers = [
      Peer.fromJson({'id': 'a'}),
      Peer.fromJson({'id': 'a'}),
      Peer.fromJson({'id': 'b'})..online = true,
      Peer.fromJson({'id': 'c'})..online = true,
    ];

    await update('a,a', 'b');
    expect(model.peers.map((peer) => peer.online), [true, true, false, true]);
    expect(events, [UpdateEvent.online]);

    await update('a', 'b');
    await update('', '');
    expect(events, hasLength(1));
  });

  test('an ID in both lists triggers one update and ends offline', () async {
    model.peers.add(Peer.fromJson({'id': 'a'}));
    await update('a', 'a');
    expect(model.peers.single.online, isFalse);
    expect(events, [UpdateEvent.online]);
  });
}
