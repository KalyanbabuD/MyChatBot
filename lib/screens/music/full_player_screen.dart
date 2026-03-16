import 'package:flutter/material.dart';
import 'package:audio_video_progress_bar/audio_video_progress_bar.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:just_audio/just_audio.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import '../../services/audio_manager.dart';
import '../../services/library_db_service.dart';
import '../../services/music_api_service.dart';
import '../../models/song_model.dart';
import '../../utils/app_theme.dart';

class FullPlayerScreen extends StatefulWidget {
  const FullPlayerScreen({super.key});

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  final AudioManager _audioManager = AudioManager();
  final LibraryDbService _dbService = LibraryDbService();
  bool _isDownloading = false;
  double _downloadProgress = 0.0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D15),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 32),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onPressed: () {
              // Show options like Add to Playlist
            },
          ),
        ],
      ),
      body: ValueListenableBuilder<SongModel?>(
        valueListenable: _audioManager.currentSongNotifier,
        builder: (context, currentSong, _) {
          if (currentSong == null) {
            return const Center(child: Text("No song playing", style: TextStyle(color: Colors.white)));
          }

          final isFav = _dbService.isFavorite(currentSong.id);
          final isDownloaded = _dbService.isDownloaded(currentSong.id);

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(),
                // Album Art Hero
                Hero(
                  tag: 'album_art_${currentSong.id}',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(30),
                    child: CachedNetworkImage(
                      imageUrl: currentSong.image,
                      width: 320,
                      height: 320,
                      fit: BoxFit.cover,
                      errorWidget: (context, url, err) => Container(
                        width: 320,
                        height: 320,
                        color: Colors.white10,
                        child: const Icon(Icons.music_note, size: 100, color: Colors.white54),
                      ),
                    ),
                  ),
                ),
                const Spacer(),

                // Title and Actions Row
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            currentSong.title.replaceAll('&quot;', '"').replaceAll('&amp;', '&'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            currentSong.subtitle.replaceAll('&quot;', '"').replaceAll('&amp;', '&'),
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.7),
                              fontSize: 16,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        isFav ? Icons.favorite : Icons.favorite_border,
                        color: isFav ? Colors.redAccent : Colors.white,
                        size: 30,
                      ),
                      onPressed: () async {
                        await _dbService.toggleFavorite(currentSong);
                        setState(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 30),

                // Progress Bar
                StreamBuilder<Duration>(
                  stream: _audioManager.audioPlayer.positionStream,
                  builder: (context, snapshot) {
                    final position = snapshot.data ?? Duration.zero;
                    final duration = _audioManager.audioPlayer.duration ?? Duration.zero;
                    return ProgressBar(
                      progress: position,
                      total: duration,
                      progressBarColor: AppTheme.accentIndigo,
                      baseBarColor: Colors.white24,
                      thumbColor: Colors.white,
                      timeLabelTextStyle: const TextStyle(color: Colors.white70),
                      onSeek: (duration) {
                        _audioManager.seek(duration);
                      },
                    );
                  },
                ),
                const SizedBox(height: 20),

                // Playback Controls
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    StreamBuilder<bool>(
                      stream: _audioManager.audioPlayer.shuffleModeEnabledStream,
                      builder: (context, snapshot) {
                        final isShuffle = snapshot.data ?? false;
                        return IconButton(
                          icon: Icon(Icons.shuffle, color: isShuffle ? AppTheme.accentIndigo : Colors.white54),
                          onPressed: () => _audioManager.toggleShuffle(),
                        );
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_previous, color: Colors.white, size: 40),
                      onPressed: () => _audioManager.playPrevious(),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: _audioManager.isLoadingNotifier,
                      builder: (context, isLoading, _) {
                        return ValueListenableBuilder<bool>(
                          valueListenable: _audioManager.isPlayingNotifier,
                          builder: (context, isPlaying, _) {
                            return GestureDetector(
                              onTap: () {
                                if (isPlaying) {
                                  _audioManager.pause();
                                } else {
                                  _audioManager.resume();
                                }
                              },
                              child: Container(
                                height: 70,
                                width: 70,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppTheme.accentIndigo,
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppTheme.accentIndigo.withOpacity(0.4),
                                      blurRadius: 15,
                                      offset: const Offset(0, 5),
                                    )
                                  ],
                                ),
                                child: isLoading 
                                  ? const Center(
                                      child: SizedBox(
                                        width: 30,
                                        height: 30,
                                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                                      ),
                                    )
                                  : Icon(
                                      isPlaying ? Icons.pause : Icons.play_arrow,
                                      color: Colors.white,
                                      size: 38,
                                    ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_next, color: Colors.white, size: 40),
                      onPressed: () => _audioManager.playNext(),
                    ),
                    StreamBuilder<LoopMode>(
                      stream: _audioManager.audioPlayer.loopModeStream,
                      builder: (context, snapshot) {
                        final loopMode = snapshot.data ?? LoopMode.off;
                        return IconButton(
                          icon: Icon(
                            loopMode == LoopMode.one ? Icons.repeat_one : Icons.repeat,
                            color: loopMode != LoopMode.off ? AppTheme.accentIndigo : Colors.white54,
                          ),
                          onPressed: () => _audioManager.toggleRepeat(),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 30),
                
                // Bottom Actions (Download)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_isDownloading)
                      Row(
                        children: [
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentIndigo),
                          ),
                          const SizedBox(width: 10),
                          Text('${(_downloadProgress * 100).toStringAsFixed(0)}%', style: const TextStyle(color: Colors.white70))
                        ],
                      )
                    else if (isDownloaded)
                      const Row(
                        children: [
                          Icon(Icons.download_done, color: Colors.green),
                          SizedBox(width: 8),
                          Text("Downloaded", style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                        ],
                      )
                    else
                      TextButton.icon(
                        onPressed: () => _downloadSong(currentSong),
                        icon: const Icon(Icons.download, color: Colors.white),
                        label: const Text("Download for Offline", style: TextStyle(color: Colors.white)),
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.white10,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        ),
                      )
                  ],
                ),
                const SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _downloadSong(SongModel song) async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
    });

    try {
      final dio = Dio();
      final dir = await getApplicationDocumentsDirectory();
      // Ensure valid filename
      final safeTitle = song.title.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      final localPath = '${dir.path}/${song.id}_$safeTitle.m4a';

      String url = song.downloadUrl;
      if (url.isEmpty) {
        // Resolve YouTube ID to a fresh direct stream URL
        url = await MusicApiService().getAudioStreamUrl(song.id);
      }
      
      if (url.isEmpty) throw "Could not resolve audio stream";
      await dio.download(
        url,
        localPath,
        onReceiveProgress: (received, total) {
          if (total != -1) {
            setState(() {
              _downloadProgress = received / total;
            });
          }
        },
      );

      await _dbService.saveDownload(song, localPath);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Download Complete!'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Download failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDownloading = false;
        });
      }
    }
  }
}
