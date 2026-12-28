class Emoticon {
  String? emoji;
  String? url;
  int? width;
  int? height;
  String? emoticonUnique;
  int? perm;
  String? unlockShowText;
  String? unlockShowColor;

  Emoticon({
    this.emoji,
    this.url,
    this.width,
    this.height,
    this.emoticonUnique,
    this.perm,
    this.unlockShowText,
    this.unlockShowColor,
  });

  factory Emoticon.fromJson(Map<String, dynamic> json) => Emoticon(
    emoji: json['emoji'] as String?,
    url: json['url'] as String?,
    width: json['width'] as int?,
    height: json['height'] as int?,
    emoticonUnique: json['emoticon_unique'] as String?,
    perm: json['perm'] as int?,
    unlockShowText: json['unlock_show_text'] as String?,
    unlockShowColor: json['unlock_show_color'] as String?,
  );
}
