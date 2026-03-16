import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import '../models/song_model.dart';

class MusicApiService {
  static final MusicApiService _instance = MusicApiService._internal();
  factory MusicApiService() => _instance;

  // Use a constant identity to ensure manifest signatures match stream requests
  static const String userAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36';

  late final YoutubeExplode _yt;

  MusicApiService._internal() {
    // We don't need a custom client if we handle headers at the request level, 
    // but youtube_explode uses internal clients. 
    // V3.0.5 handles many signatures automatically, but alignment is key.
    _yt = YoutubeExplode();
  }

  /// Fetch homepage data
  Future<Map<String, List<SongModel>>> getHomeData() async {
    try {
      final trendingFuture = _searchYouTube('Trending songs 2024');
      final teluguFuture = _searchYouTube('Latest Telugu Songs 2024');
      final hindiFuture = _searchYouTube('Latest Hindi Songs 2024');
      final tamilFuture = _searchYouTube('Latest Tamil Songs 2024');

      final results = await Future.wait([
        trendingFuture,
        teluguFuture,
        hindiFuture,
        tamilFuture
      ]);

      return {
        'trending': results[0],
        'telugu': results[1],
        'hindi': results[2],
        'tamil': results[3],
      };
    } catch (e) {
      print('Error fetching home data: $e');
      return {};
    }
  }


  /// Search songs
  Future<List<SongModel>> searchSongs(String query) async {
    return _searchYouTube(query);
  }

  /// Internal YouTube search
  Future<List<SongModel>> _searchYouTube(String query) async {
    try {
      final searchList = await _yt.search.search(query);

      return searchList.map((video) {
        return SongModel(
          id: video.id.value,
          title: video.title,
          subtitle: video.author,
          image: video.thumbnails.highResUrl,
          downloadUrl: '',
          duration: video.duration?.inSeconds.toString() ?? '0',
          url: video.url,
        );
      }).toList();
    } catch (e) {
      print('YouTube Search Error: $e');
      return [];
    }
  }

  /// Get fresh audio stream info
  Future<StreamInfo?> getAudioStreamInfo(String videoId) async {
    try {
      // "Prime" the library by fetching video metadata first. 
      // This often initializes the deciphering logic more reliably.
      final video = await _yt.videos.get(videoId);
      final manifest = await _yt.videos.streamsClient.getManifest(videoId);
      
      // Signature Auditor: Find a stream with a deciphered 'n' parameter
      final allStreams = manifest.streams; // Changed from audioOnly to all streams (to check itag 18, etc)
      AudioStreamInfo? authorizedStream;
      
      print("--- SIGNATURE AUDIT for ${video.title} ---");
      for (var s in allStreams) {
        if (s is AudioStreamInfo || s.tag == 18) {
          final nParam = s.url.queryParameters['n'] ?? '';
          final hasSig = s.url.queryParameters.containsKey('sig') || s.url.queryParameters.containsKey('lsid');
          print("itag ${s.tag}: n-len=${nParam.length}, has_sig=$hasSig");
          
          if (authorizedStream == null && nParam.length > 20 && s is AudioStreamInfo) {
            authorizedStream = s;
          }
        }
      }

      if (authorizedStream != null) {
        print("Result: Found Authorized Audio Stream (itag ${authorizedStream.tag})");
        return authorizedStream;
      }

      // Fallback to itag 18 if AudioOnly is blocked
      try {
        final itag18 = allStreams.firstWhere((s) => s.tag == 18);
        print("Result: Found itag 18 (Muxed) as fallback");
        return itag18;
      } catch (_) {}

      // Check for HLS manifest (often bypasses 403 issues)
      if (manifest.hls.isNotEmpty) {
        print("Result: Using HLS Fallback");
      }

      if (allStreams.isEmpty) return null;

      // Fallback: Use standard priority
      try {
        return allStreams.firstWhere((s) => s.tag == 140);
      } catch (_) {
        try {
          return allStreams.firstWhere((s) => s.tag == 251);
        } catch (_) {
          return allStreams.withHighestBitrate();
        }
      }
    } catch (e) {
      print("Stream resolve error for $videoId: $e");
      return null;
    }
  }

  /// Get fresh audio stream URL or HLS manifest
  Future<Map<String, String>> getAudioSourceData(String videoId) async {
    try {
      final manifest = await _yt.videos.streamsClient.getManifest(videoId);
      
      if (manifest.hls.isNotEmpty) {
        return {
          'url': manifest.hls.first.url.toString(),
          'type': 'hls',
        };
      }

      final info = await getAudioStreamInfo(videoId);
      if (info != null) {
        return {
          'url': info.url.toString(),
          'type': 'progressive',
          'tag': info.tag.toString(),
        };
      }
    } catch (e) {
      print("Source data fetch error: $e");
    }
    return {};
  }

  /// Get fresh audio stream URL
  Future<String> getAudioStreamUrl(String videoId) async {
    final info = await getAudioStreamInfo(videoId);
    if (info != null) {
      print("Resolved stream: ${info.tag} (${info.container}) for $videoId");
      return info.url.toString();
    }
    return '';
  }

  /// Dispose YoutubeExplode
  void dispose() {
    _yt.close();
  }
}