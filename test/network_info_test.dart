import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_usage/models/network_info.dart';

void main() {
  test('parses an ipinfo.io payload', () {
    final info = PublicNetworkInfo.fromJson(const {
      'ip': '154.160.2.42',
      'city': 'Accra',
      'region': 'Greater Accra',
      'country': 'GH',
      'org': 'AS30986 Scancom Limited',
      'timezone': 'Africa/Accra',
    });

    expect(info.ip, '154.160.2.42');
    expect(info.place, 'Accra, Greater Accra, GH');
    expect(info.isp, contains('Scancom'));
    expect(info.timezone, 'Africa/Accra');
    expect(info.isEmpty, isFalse);
  });

  test('place drops empty parts and duplicates', () {
    const info = PublicNetworkInfo(
      ip: '1.2.3.4',
      city: 'X',
      region: 'X',
    );
    expect(info.place, 'X');

    const empty = PublicNetworkInfo(ip: '');
    expect(empty.place, isEmpty);
    expect(empty.isEmpty, isTrue);
  });
}
