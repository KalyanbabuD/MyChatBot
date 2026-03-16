import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:flutter/material.dart';
import '../models/song_model.dart';
import '../main.dart'; // To access navigatorKey
import 'library_db_service.dart';
import 'music_api_service.dart';
import 'package:dio/dio.dart' as d;

class AudioManager {
  static final AudioManager _instance = AudioManager._internal();
  factory AudioManager() => _instance;

  final AudioPlayer audioPlayer = AudioPlayer();
  
  // State Notifiers
  final ValueNotifier<SongModel?> currentSongNotifier = ValueNotifier<SongModel?>(null);
  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isLoadingNotifier = ValueNotifier<bool>(false);
  
  // Playlist Management
  List<SongModel> currentQueue = [];
  int currentIndex = -1;

  // Identity System
  static const Map<String, String> _androidAppHeaders = {
    'User-Agent': 'com.google.android.youtube/19.12.35 (Linux; U; Android 14; en_US; vivo V2250; Build/UDC; )',
  };

  static const Map<String, String> _androidTvHeaders = {
    'User-Agent': 'Mozilla/5.0 (Viera; rv:34.0) Gecko/20100101 Firefox/34.0',
    'Origin': 'https://www.youtube.com',
    'Range': 'bytes=0-', // Added Range header
  };

  static const Map<String, String> _iosAppHeaders = {
    'User-Agent': 'com.google.ios.youtube/19.12.2 (iPhone16,2; U; CPU iOS 17_4_1 like Mac OS X; en_US)',
  };

  AudioManager._internal() {
    _initStreams();
  }

  void _initStreams() {
    audioPlayer.playerStateStream.listen((state) {
      isPlayingNotifier.value = state.playing;
      isLoadingNotifier.value = state.processingState == ProcessingState.buffering || 
                               state.processingState == ProcessingState.loading;
      if (state.processingState == ProcessingState.completed) {
        playNext();
      }
    });

    audioPlayer.playbackEventStream.listen((event) {}, onError: (Object e, StackTrace st) {
      print("Playback Stream Error: $e");
    });

    audioPlayer.currentIndexStream.listen((index) {
      if (index != null && currentQueue.isNotEmpty && index < currentQueue.length) {
        currentIndex = index;
        currentSongNotifier.value = currentQueue[index];
      }
    });
  }

  Future<void> playSong(SongModel song, {List<SongModel>? queue, Map<String, String>? overrideHeaders}) async {
    if (queue != null) {
      currentQueue = queue;
    } else {
      if (!currentQueue.any((s) => s.id == song.id)) {
        currentQueue = [song];
      }
    }
    
    currentIndex = currentQueue.indexWhere((s) => s.id == song.id);
    if (currentIndex == -1) {
      currentIndex = 0;
      currentQueue.insert(0, song);
    }
    
    currentSongNotifier.value = song;
    isLoadingNotifier.value = true;
    final List<SongModel> downloads = LibraryDbService().getDownloads();

    try {
      final isDownloaded = downloads.any((element) => element.id == song.id);
      String streamUrl = '';

      if (isDownloaded) {
        final rawList = LibraryDbService().getRawDownloads();
        final doc = rawList.firstWhere((e) => e['id'] == song.id, orElse: () => {});
        streamUrl = doc['localPath']?.toString() ?? '';
      } else {
        final sourceData = await MusicApiService().getAudioSourceData(song.id);
        streamUrl = sourceData['url'] ?? '';
      }

      if (streamUrl.isEmpty) throw Exception("Could not resolve stream URL");

      final List<AudioSource> audioSources = [];
      
      // Default to Android TV headers as they are the most permissive
      final effectiveHeaders = overrideHeaders ?? _androidTvHeaders;
      
      audioSources.add(_createAudioSource(song, streamUrl, isDownloaded, headers: effectiveHeaders));

      // Build the rest of the playlist
      for (int i = 0; i < currentQueue.length; i++) {
        if (i == currentIndex) continue;
        final s = currentQueue[i];
        final isSDownloaded = downloads.any((element) => element.id == s.id);
        if (isSDownloaded) {
          final rawList = LibraryDbService().getRawDownloads();
          final doc = rawList.firstWhere((e) => e['id'] == s.id, orElse: () => {});
          final path = doc['localPath']?.toString() ?? '';
          if (path.isNotEmpty) {
            audioSources.add(_createAudioSource(s, path, true));
          }
        } else if (s.downloadUrl.isNotEmpty) {
          audioSources.add(_createAudioSource(s, s.downloadUrl, false, headers: effectiveHeaders));
        }
      }

      final playlist = ConcatenatingAudioSource(children: audioSources);
      
      // Attempt playback
      try {
        await audioPlayer.setAudioSource(playlist, initialIndex: 0);
        await audioPlayer.play();
      } catch (e) {
        // Simple 403 detection in JustAudio is hard, so we catch all and retry with TV if not already tried
        if (overrideHeaders == null) {
          print("Playback failed with default, retrying with TV headers...");
          return playSong(song, queue: queue, overrideHeaders: _androidTvHeaders);
        }
        rethrow;
      }

      _resolveRemainingSongs(downloads);

    } catch (e) {
      print("Error playing audio: $e");
      _showError("Failed to play: Check Logcat (403)");
    }
  }

  AudioSource _createAudioSource(SongModel song, String url, bool isLocal, {Map<String, String>? headers}) {
    final uri = isLocal ? Uri.file(url) : Uri.parse(url);
    return AudioSource.uri(
      uri,
      headers: isLocal ? null : (headers ?? {
        'User-Agent': MusicApiService.userAgent,
        'Referer': 'https://www.youtube.com/',
      }),
      tag: MediaItem(
        id: song.id,
        album: song.subtitle,
        title: song.title,
        duration: Duration(seconds: int.tryParse(song.duration) ?? 0),
        artUri: Uri.tryParse(song.image),
      ),
    );
  }

  Future<void> _resolveRemainingSongs(List<SongModel> downloads) async {
    if (audioPlayer.audioSource is! ConcatenatingAudioSource) return;
    final playlist = audioPlayer.audioSource as ConcatenatingAudioSource;

    for (var s in currentQueue) {
      bool alreadyAdded = false;
      for (var source in playlist.children) {
        if (source is UriAudioSource && (source.tag as MediaItem).id == s.id) {
          alreadyAdded = true;
          break;
        }
      }
      if (alreadyAdded) continue;

      final isDownloaded = downloads.any((element) => element.id == s.id);
      if (!isDownloaded && s.downloadUrl.isEmpty) {
        try {
          final audioInfo = await MusicApiService().getAudioStreamInfo(s.id);
          if (audioInfo != null) {
            playlist.add(_createAudioSource(s, audioInfo.url.toString(), false));
          }
        } catch (e) {
          print("Background resolve error for ${s.title}: $e");
        }
      }
    }
  }

  Future<void> playYoutubeTest() async {
    final testSong = SongModel(
      id: 'sUuLY8-LjKM',
      title: 'YouTube Stream Test',
      subtitle: 'Testing YouTube Authorization',
      image: 'https://i.ytimg.com/vi/sUuLY8-LjKM/hqdefault.jpg',
      downloadUrl: '',
      url: 'https://www.youtube.com/watch?v=sUuLY8-LjKM',
      duration: '213',
    );
    await playSong(testSong);
  }

  Future<void> diagnoseNetwork() async {
    final videoId = 'sUuLY8-LjKM';
    print("--- STARTING NETWORK DIAGNOSIS (SWEEP MODE) ---");
    _showError("Sweeping Identities...");

    try {
      final info = await MusicApiService().getAudioStreamInfo(videoId);
      if (info == null) {
        _showError("Fail: Stream Resolve Error");
        return;
      }
      
      final url = info.url.toString();
      final nParam = info.url.queryParameters['n'] ?? '';
      print("DECIPHERING CHECK: n-parameter is ${nParam.length} characters long.");
      
      // Sanitized URL check (for logs)
      final sanitizedUrl = url.split('?').first + "?itag=${info.tag}&" + info.url.queryParameters.entries
        .where((e) => ['sig', 'lsid', 'n', 'ratebypass'].contains(e.key))
        .map((e) => "${e.key}=${e.value.substring(0, (e.value.length > 5 ? 5 : e.value.length))}...")
        .join('&');
      print("SANITIZED URL: $sanitizedUrl");
      
      if (nParam.isEmpty) {
        print(">>> WARNING: n-parameter is MISSING! Rejection is 99% guaranteed. <<<");
      }
      
      final dio = d.Dio();
      final identities = {
        'Android TV': _androidTvHeaders,
        'iOS App': _iosAppHeaders,
        'Android App': _androidAppHeaders,
        'Identity-less': <String, String>{},
      };

      for (var entry in identities.entries) {
        print("Testing Identity: ${entry.key}...");
        try {
          final resp = await dio.get(
            url, 
            options: d.Options(
              headers: entry.value.isEmpty ? {'User-Agent': MusicApiService.userAgent} : entry.value, 
              validateStatus: (_) => true
            )
          );
          print("Result for ${entry.key}: ${resp.statusCode}");
          if (resp.statusCode == 200) {
            print(">>> SUCCESS! Identity '${entry.key}' is the winner! <<<");
            _showError("Success: ${entry.key} Works!");
            return;
          }
        } catch (e) {
          print("Error testing ${entry.key}: $e");
        }
      }
      _showError("All Identities Blocked (403)");
    } catch (e) {
      _showError("Diagnosis Fatal Error: $e");
    }
  }

  Future<void> playStaticTest() async {
    final testSong = SongModel(
      id: 'test_static',
      title: 'Static Audio Test',
      subtitle: 'Testing Internal Player',
      image: 'https://images.unsplash.com/photo-1470225620780-dba8ba36b745',
      downloadUrl: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
      url: 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3',
      duration: '372',
    );

    currentQueue = [testSong];
    currentIndex = 0;
    currentSongNotifier.value = testSong;

    try {
      final cleanSource = AudioSource.uri(Uri.parse(testSong.url), tag: MediaItem(
        id: testSong.id,
        album: testSong.subtitle,
        title: testSong.title,
        duration: const Duration(seconds: 372),
        artUri: Uri.tryParse(testSong.image),
      ));
      await audioPlayer.setAudioSource(cleanSource);
      await audioPlayer.play();
    } catch (e) {
      _showError("Static Test Failed: $e");
    }
  }

  void _showError(String message) {
    if (navigatorKey.currentContext != null) {
      ScaffoldMessenger.of(navigatorKey.currentContext!).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.indigo),
      );
    }
  }

  Future<void> pause() async => await audioPlayer.pause();
  Future<void> resume() async => await audioPlayer.play();
  
  Future<void> playNext() async {
    if (audioPlayer.hasNext) {
      await audioPlayer.seekToNext();
      await audioPlayer.play();
    } else if (currentQueue.isNotEmpty) {
      await audioPlayer.seek(Duration.zero, index: 0);
      await audioPlayer.play();
    }
  }

  Future<void> playPrevious() async {
    if (audioPlayer.position.inSeconds > 5) {
      await audioPlayer.seek(Duration.zero);
    } else if (audioPlayer.hasPrevious) {
      await audioPlayer.seekToPrevious();
      await audioPlayer.play();
    }
  }

  Future<void> seek(Duration position) async {
    await audioPlayer.seek(position);
  }

  void toggleShuffle() {
    audioPlayer.setShuffleModeEnabled(!audioPlayer.shuffleModeEnabled);
  }

  void toggleRepeat() {
    audioPlayer.setLoopMode(
      audioPlayer.loopMode == LoopMode.off ? LoopMode.all : 
      audioPlayer.loopMode == LoopMode.all ? LoopMode.one : LoopMode.off
    );
  }
}