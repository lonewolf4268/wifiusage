// Manual check for the network card: local IPs, public IP/location and a
// real download/upload/latency measurement.
import 'dart:io';

import 'package:wifi_usage/services/network_service.dart';

Future<void> main() async {
  const service = NetworkService();

  final local = await service.localIpv4();
  stdout.writeln('local interfaces: $local');

  final info = await service.fetchPublicInfo();
  stdout.writeln('public ip: ${info?.ip}');
  stdout.writeln('place:     ${info?.place}');
  stdout.writeln('isp:       ${info?.isp}');

  final result = await service.runSpeedTest(
    onStatus: (status) => stdout.writeln('[speed] $status'),
  );
  stdout.writeln('download:  ${result.downloadMbps.toStringAsFixed(1)} Mbps');
  stdout.writeln('upload:    ${result.uploadMbps.toStringAsFixed(1)} Mbps');
  stdout.writeln('latency:   ${result.latencyMs} ms');
}
