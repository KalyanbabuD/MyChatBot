class SongModel {
  final String id;
  final String title;
  final String subtitle;
  final String image;
  final String downloadUrl;
  final String duration;
  final String url;

  SongModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.image,
    required this.downloadUrl,
    required this.duration,
    required this.url,
  });

  factory SongModel.fromJson(Map<String, dynamic> json) {
    // Extract highest quality audio stream
    String audioUrl = '';
    if (json['downloadUrl'] != null && json['downloadUrl'] is List) {
      List downloads = json['downloadUrl'];
      if (downloads.isNotEmpty) {
        // Try to get 320kbps or the last one (usually highest quality)
        final bestQuality = downloads.firstWhere(
          (d) => d['quality'] == '320kbps',
          orElse: () => downloads.last,
        );
        audioUrl = bestQuality['url'] ?? '';
      }
    }

    // Extract best image
    String imageUrl = '';
    if (json['image'] != null && json['image'] is List) {
      List images = json['image'];
      if (images.isNotEmpty) {
        // usually 500x500 is the last one
        imageUrl = images.last['url'] ?? '';
      }
    }

    return SongModel(
      id: json['id']?.toString() ?? '',
      title: _decodeHtml(json['name'] ?? json['title'] ?? 'Unknown Title'),
      subtitle: _decodeHtml(json['subtitle'] ?? json['primaryArtists'] ?? 'Unknown Artist'),
      image: imageUrl,
      downloadUrl: audioUrl,
      duration: json['duration']?.toString() ?? '0',
      url: json['url']?.toString() ?? '',
    );
  }

  // Simple HTML entity decoder for standard quotes/ampersands common in JioSaavn
  static String _decodeHtml(String text) {
    return text
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'image': image,
      'downloadUrl': downloadUrl,
      'duration': duration,
      'url': url,
    };
  }

  factory SongModel.fromMap(Map<dynamic, dynamic> map) {
    return SongModel(
      id: map['id']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      subtitle: map['subtitle']?.toString() ?? '',
      image: map['image']?.toString() ?? '',
      downloadUrl: map['downloadUrl']?.toString() ?? '',
      duration: map['duration']?.toString() ?? '0',
      url: map['url']?.toString() ?? '',
    );
  }
}
