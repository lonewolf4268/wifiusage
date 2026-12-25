import 'package:flutter_test/flutter_test.dart';
import 'package:wifi_usage/models/wifi_link_info.dart';

void main() {
  group('WifiLinkInfo', () {
    test('derives band and quality from signal strength', () {
      const link = WifiLinkInfo(
        interfaceName: 'wlp1s0',
        ssid: 'INCREDIBLE',
        signalDbm: -48,
        frequencyMhz: 5180,
        linkRateMbps: 866.7,
        connected: true,
      );

      expect(link.bandLabel, '5 GHz');
      expect(link.effectivePercent, 100);
      expect(link.qualityLabel, 'Excellent');
      expect(link.linkRateMbps!.round(), 867);
    });

    test('prefers an explicit signal percentage', () {
      const link = WifiLinkInfo(
        interfaceName: 'wlp1s0',
        signalDbm: -60,
        signalPercent: 60,
        frequencyMhz: 2437,
      );
      expect(link.bandLabel, '2.4 GHz');
      expect(link.effectivePercent, 60);
      expect(link.qualityLabel, 'Good');
    });

    test('maps 6 GHz and weak signals', () {
      const sixGHz = WifiLinkInfo(
        interfaceName: 'wlp1s0',
        frequencyMhz: 5925,
        signalPercent: 80,
      );
      expect(sixGHz.bandLabel, '6 GHz');
      expect(sixGHz.qualityLabel, 'Excellent');

      const weak = WifiLinkInfo(interfaceName: 'wlp1s0', signalPercent: 24);
      expect(weak.qualityLabel, 'Weak');

      const fair = WifiLinkInfo(interfaceName: 'wlp1s0', signalPercent: 30);
      expect(fair.qualityLabel, 'Fair');
    });

    test('converts dBm to a clamped percentage', () {
      expect(WifiLinkInfo.dbmToPercent(-100), 0);
      expect(WifiLinkInfo.dbmToPercent(-70), 60);
      expect(WifiLinkInfo.dbmToPercent(-48), 100);
      expect(WifiLinkInfo.dbmToPercent(-30), 100);
    });
  });
}
