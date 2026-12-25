/// Public IP and geolocation details returned by an IP information service.
class PublicNetworkInfo {
  const PublicNetworkInfo({
    required this.ip,
    this.city = '',
    this.region = '',
    this.country = '',
    this.isp = '',
    this.timezone = '',
  });

  final String ip;
  final String city;
  final String region;
  final String country;

  /// ISP / organisation, e.g. "AS30986 Scancom Limited".
  final String isp;
  final String timezone;

  factory PublicNetworkInfo.fromJson(Map<String, dynamic> json) {
    return PublicNetworkInfo(
      ip: '${json['ip'] ?? ''}',
      city: '${json['city'] ?? ''}',
      region: '${json['region'] ?? ''}',
      country: '${json['country'] ?? ''}',
      isp: '${json['org'] ?? ''}',
      timezone: '${json['timezone'] ?? ''}',
    );
  }

  /// "Accra, Greater Accra, GH" (deduplicated, empty parts removed).
  String get place {
    final parts = <String>[];
    for (final value in [city, region, country]) {
      if (value.isNotEmpty && !parts.contains(value)) parts.add(value);
    }
    return parts.join(', ');
  }

  bool get isEmpty => ip.isEmpty;
}
