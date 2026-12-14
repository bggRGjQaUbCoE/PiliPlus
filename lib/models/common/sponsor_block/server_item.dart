class SponsorBlockServerItem {
  final String url;
  final String? owner;
  final String? role;
  final String? region;
  final String? mode;
  final String? ipStack;
  final String? providerName;

  const SponsorBlockServerItem({
    required this.url,
    this.owner,
    this.role,
    this.region,
    this.mode,
    this.ipStack,
    this.providerName,
  });

  static String? normalizeUrl(dynamic raw) {
    if (raw is! String) return null;
    var trimmed = raw.trim();
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return null;
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed.isEmpty ? null : trimmed;
  }

  factory SponsorBlockServerItem.fromJson(Map<String, dynamic> json) {
    final normalized =
        normalizeUrl(json['url'] ?? json['blockServer'] ?? json['server']) ??
        '';
    final provider = json['provider'];
    final providerName = switch (provider) {
      Map<String, dynamic> map => map['name']?.toString(),
      String name => name,
      _ => json['providerName']?.toString(),
    };
    return SponsorBlockServerItem(
      url: normalized,
      owner: _nonEmpty(json['owner']),
      role: _nonEmpty(json['role']),
      region: _nonEmpty(json['region']),
      mode: _nonEmpty(json['mode']),
      ipStack: _nonEmpty(json['ipStack']),
      providerName: _nonEmpty(providerName),
    );
  }

  static String? _nonEmpty(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }

  Map<String, dynamic> toJson() => {
    'url': url,
    'owner': ?owner,
    'role': ?role,
    'region': ?region,
    'mode': ?mode,
    'ipStack': ?ipStack,
    'providerName': ?providerName,
  };

  String get subtitle {
    final parts = <String>[
      if (region != null) region!,
      if (role != null) role!,
      if (ipStack != null) ipStack!,
      if (mode != null) mode!,
      if (owner != null) owner!,
    ];
    return parts.join(' · ');
  }

  static List<SponsorBlockServerItem> parseList(dynamic decoded) {
    final result = <SponsorBlockServerItem>[];
    final seen = <String>{};

    void addItem(SponsorBlockServerItem item) {
      if (item.url.isNotEmpty && seen.add(item.url)) {
        result.add(item);
      }
    }

    void parseIterable(Iterable items) {
      for (final item in items) {
        if (item is String) {
          final url = normalizeUrl(item);
          if (url != null) {
            addItem(SponsorBlockServerItem(url: url));
          }
        } else if (item is Map<String, dynamic>) {
          addItem(SponsorBlockServerItem.fromJson(item));
        }
      }
    }

    if (decoded is List) {
      parseIterable(decoded);
    } else if (decoded is Map<String, dynamic>) {
      if (decoded['servers'] case final List servers) {
        parseIterable(servers);
      } else {
        addItem(SponsorBlockServerItem.fromJson(decoded));
      }
    }

    return result;
  }
}
