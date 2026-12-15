import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/http/flash_drop_protocol.dart';
import 'package:PiliPlus/http/flash_drop_servers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'BiliFlashDrop uses one SHA-256 round and four lowercase hex digits',
    () {
      expect(FlashDropProtocol.prefix('BV1Yo3sz6EbG'), '0000');
      expect(FlashDropProtocol.prefix('abc'), 'ba78');
    },
  );

  test('the hash bucket is filtered by BV, CID and supported actions', () {
    const row = {'actionType': 'skip', 'cid': '12'};
    final groups = [
      {
        'videoID': 'other',
        'segments': [row],
      },
      {
        'videoID': 'target',
        'segments': [
          null,
          {...row, 'cid': 13},
          {...row, 'actionType': 'mute'},
          {...row, 'cid': 12},
          row,
        ],
      },
    ];
    final selected = FlashDropProtocol.segments(groups, 'target', 12);
    expect(selected.map((e) => e['cid']), [12, '12']);
    expect(FlashDropProtocol.segments(groups, 'missing', 12), isEmpty);
  });

  test('custom addresses accept local proxies and avoid duplicate /api', () {
    expect(
      FlashDropNode.normalize(' https://example.org/api/ '),
      'https://example.org',
    );
    expect(
      FlashDropNode.normalize('http://[::1]:8080/proxy/'),
      'http://[::1]:8080/proxy',
    );
    for (final raw in [
      'file:///x',
      'https://a:b@host',
      'https://host?q=1',
      'https://host#id',
      'https://bad host',
      '',
    ]) {
      expect(FlashDropNode.normalize(raw), isNull);
    }
  });

  test('the offline directory includes all three original stack labels', () {
    final nodes = FlashDropNode.parse(
      File('assets/flash_drop_servers.json').readAsStringSync(),
    );
    expect(nodes.map((n) => n.stack).toSet(), {'All', 'IPv4', 'IPv6'});
    expect(nodes.map((n) => n.url).toSet(), hasLength(nodes.length));
  });

  test(
    'bad directory records are skipped and a broken feed triggers fallback',
    () {
      final data = jsonEncode({
        'schemaVersion': 4,
        'servers': [
          {'url': 'https://valid/', 'ipStack': 'All'},
          {'url': 'https://valid', 'ipStack': 'All'},
          {'url': 'http://cleartext', 'ipStack': 'IPv4'},
          {'url': 'https://invalid', 'ipStack': 'none'},
        ],
      });
      expect(FlashDropNode.parse(data).single.url, 'https://valid');
      expect(() => FlashDropNode.parse('{}'), throwsFormatException);
    },
  );
}
