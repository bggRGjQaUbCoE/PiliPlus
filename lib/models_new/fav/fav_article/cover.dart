class Cover {
  String? url;
  num? width;
  num? height;

  bool get isCacheWidth =>
      width != null && height != null ? width! <= height! : true;

  Cover({
    this.url,
    this.width,
    this.height,
  });

  factory Cover.fromJson(Map<String, dynamic> json) => Cover(
    url: json['url'] as String?,
    width: json['width'] as num?,
    height: json['height'] as num?,
  );
}
