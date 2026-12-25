import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../models/network_info.dart';

class SpeedTestCancelledException implements Exception {
  const SpeedTestCancelledException();
}

class SpeedTestResult {
  const SpeedTestResult({
    required this.downloadMbps,
    required this.uploadMbps,
    required this.latencyMs,
    required this.measuredAt,
  });

  final double downloadMbps;
  final double uploadMbps;
  final int latencyMs;
  final DateTime measuredAt;
}

/// Reads local addresses, public IP/location, and performs a cancellable
/// HTTP-based download/upload/latency measurement.
class NetworkService {
  const NetworkService({
    this.publicInfoUrl = 'https://ipinfo.io/json',
    this.speedBaseUrl = 'https://speed.cloudflare.com',
  });

  final String publicInfoUrl;
  final String speedBaseUrl;

  static const _requestTimeout = Duration(seconds: 15);
  static const _phaseTimeout = Duration(seconds: 60);

  /// Non-loopback IPv4 interfaces, e.g. wlp1s0 -> 192.168.100.77.
  Future<List<({String name, String address})>> localIpv4() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
      includeLinkLocal: false,
    );
    final result = <({String name, String address})>[];
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        result.add((name: interface.name, address: address.address));
      }
    }
    return result;
  }

  Future<PublicNetworkInfo?> fetchPublicInfo() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client
          .getUrl(Uri.parse(publicInfoUrl))
          .timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.userAgentHeader, 'wifi-usage');
      final response =
      await request.close().timeout(const Duration(seconds: 12));
      if (response.statusCode != HttpStatus.ok) return null;
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 12));
      return PublicNetworkInfo.fromJson(
        jsonDecode(body) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Runs latency, download, and upload measurements.
  Future<SpeedTestResult> runSpeedTest({
    void Function(String status)? onStatus,
    void Function(void Function() cancel)? onRegisterCancel,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    var cancelled = false;

    onRegisterCancel?.call(() {
      cancelled = true;
      client.close(force: true);
    });

    void checkCancelled() {
      if (cancelled) throw const SpeedTestCancelledException();
    }

    try {
      onStatus?.call('Measuring latency…');
      final latency = await _measureLatency(client, checkCancelled);
      checkCancelled();

      onStatus?.call('Testing download…');
      final download = await _measureDownload(client, onStatus, checkCancelled);
      checkCancelled();

      onStatus?.call('Testing upload…');
      final upload = await _measureUpload(client, onStatus, checkCancelled);
      checkCancelled();

      return SpeedTestResult(
        downloadMbps: download,
        uploadMbps: upload,
        latencyMs: latency,
        measuredAt: DateTime.now(),
      );
    } catch (e) {
      if (cancelled) throw const SpeedTestCancelledException();
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  static const _latencySamples = 4;

  Future<int> _measureLatency(
      HttpClient client,
      void Function() checkCancelled,
      ) async {
    final samples = <int>[];
    for (var i = 0; i < _latencySamples; i++) {
      checkCancelled();
      final watch = Stopwatch()..start();
      final request = await client
          .getUrl(Uri.parse('$speedBaseUrl/__down?bytes=0'))
          .timeout(_requestTimeout);
      final response = await request.close().timeout(_requestTimeout);
      await for (final _ in response.timeout(_phaseTimeout)) {
        checkCancelled();
      }
      watch.stop();
      samples.add(watch.elapsedMilliseconds);
    }
    samples.sort();
    final mid = samples.length ~/ 2;
    if (samples.length.isEven) {
      return ((samples[mid - 1] + samples[mid]) / 2).round();
    }
    return samples[mid];
  }

  static const _downloadSizesMiB = [10, 25, 50];

  Future<double> _measureDownload(
      HttpClient client,
      void Function(String status)? onStatus,
      void Function() checkCancelled,
      ) async {
    var best = 0.0;
    for (final mib in _downloadSizesMiB) {
      checkCancelled();
      final bytes = mib * 1024 * 1024;
      onStatus?.call('Testing download ($mib MiB)…');
      final watch = Stopwatch()..start();
      final request = await client
          .getUrl(Uri.parse('$speedBaseUrl/__down?bytes=$bytes'))
          .timeout(_requestTimeout);
      final response = await request.close().timeout(_requestTimeout);
      var received = 0;
      await for (final chunk in response.timeout(_phaseTimeout)) {
        checkCancelled();
        received += chunk.length;
      }
      watch.stop();

      final seconds = watch.elapsedMicroseconds / 1e6;
      if (seconds > 0) {
        final mbps = received * 8 / seconds / 1e6;
        if (mbps > best) best = mbps;
      }
      if (watch.elapsed.inSeconds >= 3) break;
    }
    return best;
  }

  static const _uploadSizesMiB = [2, 8, 20];

  Future<double> _measureUpload(
      HttpClient client,
      void Function(String status)? onStatus,
      void Function() checkCancelled,
      ) async {
    var best = 0.0;
    for (final mib in _uploadSizesMiB) {
      checkCancelled();
      final size = mib * 1024 * 1024;
      onStatus?.call('Testing upload ($mib MiB)…');
      final body = _payload(size);

      final watch = Stopwatch()..start();
      final request = await client
          .postUrl(Uri.parse('$speedBaseUrl/__up'))
          .timeout(_requestTimeout);
      request.contentLength = body.length;
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/octet-stream',
      );
      request.add(body);
      final response = await request.close().timeout(_requestTimeout);
      await for (final _ in response.timeout(_phaseTimeout)) {
        checkCancelled();
      }
      watch.stop();

      final seconds = watch.elapsedMicroseconds / 1e6;
      if (seconds > 0) {
        final mbps = body.length * 8 / seconds / 1e6;
        if (mbps > best) best = mbps;
      }
      if (watch.elapsed.inSeconds >= 3) break;
    }
    return best;
  }

  static Uint8List _payload(int size) {
    final seed = Uint8List.fromList(
      List<int>.generate(64 * 1024, (i) => (i * 31 + 7) & 0xff),
    );
    final data = Uint8List(size);
    var offset = 0;
    while (offset < size) {
      final count = math.min(seed.length, size - offset);
      data.setRange(offset, offset + count, seed);
      offset += count;
    }
    return data;
  }
}