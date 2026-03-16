import 'package:flutter/material.dart';
import '../../services/library_db_service.dart';
import '../../services/audio_manager.dart';
import '../../models/song_model.dart';
import '../../utils/app_theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'mini_player.dart';
import 'full_player_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final LibraryDbService _dbService = LibraryDbService();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _playSong(SongModel song, List<SongModel> queue) {
    AudioManager().playSong(song, queue: queue);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const FullPlayerScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D15),
      appBar: AppBar(
        title: const Text('My Library', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.accentIndigo,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(text: 'Favorites'),
            Tab(text: 'Downloads'),
            Tab(text: 'Playlists'),
          ],
        ),
      ),
      body: Stack(
        children: [
          TabBarView(
            controller: _tabController,
            children: [
              _buildFavoritesTab(),
              _buildDownloadsTab(),
              _buildPlaylistsTab(),
            ],
          ),
          const Positioned(
            bottom: 30, 
            left: 12, 
            right: 12, 
            child: FloatingMusicPlayer()
          ),
        ],
      ),
    );
  }

  Widget _buildFavoritesTab() {
    final favorites = _dbService.getFavorites();
    if (favorites.isEmpty) {
      return const Center(child: Text("No favorites yet", style: TextStyle(color: Colors.white54)));
    }

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 100),
      itemCount: favorites.length,
      itemBuilder: (context, index) {
        return _buildSongTile(favorites[index], favorites);
      },
    );
  }

  Widget _buildDownloadsTab() {
    final downloads = _dbService.getDownloads();
    if (downloads.isEmpty) {
      return const Center(child: Text("No downloaded songs", style: TextStyle(color: Colors.white54)));
    }

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 100),
      itemCount: downloads.length,
      itemBuilder: (context, index) {
        return _buildSongTile(downloads[index], downloads, isDownloaded: true);
      },
    );
  }

  Widget _buildPlaylistsTab() {
    final playlists = _dbService.getPlaylists();
    if (playlists.isEmpty) {
      return const Center(child: Text("No playlists created", style: TextStyle(color: Colors.white54)));
    }

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 100),
      itemCount: playlists.length,
      itemBuilder: (context, index) {
        final pl = playlists[index];
        final List songsRaw = pl['songs'] ?? [];
        return ListTile(
          leading: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: AppTheme.accentIndigo.withOpacity(0.3),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.queue_music, color: Colors.white),
          ),
          title: Text(pl['name'] ?? 'Playlist', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          subtitle: Text('${songsRaw.length} songs', style: const TextStyle(color: Colors.white54)),
          onTap: () {
            // Can push to a PlaylistDetailScreen here
          },
        );
      },
    );
  }

  Widget _buildSongTile(SongModel song, List<SongModel> queue, {bool isDownloaded = false}) {
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: CachedNetworkImage(
          imageUrl: song.image,
          width: 50,
          height: 50,
          fit: BoxFit.cover,
          errorWidget: (context, url, err) => Container(
            color: Colors.white10,
            child: const Icon(Icons.music_note, color: Colors.white54),
          ),
        ),
      ),
      title: Text(
        song.title.replaceAll('&quot;', '"').replaceAll('&amp;', '&'),
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Row(
        children: [
          if (isDownloaded) 
            const Padding(
              padding: EdgeInsets.only(right: 6.0),
              child: Icon(Icons.download_done, color: Colors.green, size: 14),
            ),
          Expanded(
            child: Text(
              song.subtitle.replaceAll('&quot;', '"').replaceAll('&amp;', '&'),
              style: const TextStyle(color: Colors.white54),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      trailing: IconButton(
        icon: const Icon(Icons.more_vert, color: Colors.white70),
        onPressed: () {
          showModalBottomSheet(
            context: context,
            backgroundColor: const Color(0xFF1E1E2C),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
            ),
            builder: (context) {
              return SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.favorite_border, color: Colors.white),
                      title: const Text('Add to Favorites', style: TextStyle(color: Colors.white)),
                      onTap: () {
                        _dbService.toggleFavorite(song);
                        Navigator.pop(context);
                      },
                    ),
                    if (isDownloaded)
                      ListTile(
                        leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                        title: const Text('Delete Download', style: TextStyle(color: Colors.redAccent)),
                        onTap: () async {
                          await _dbService.removeDownload(song.id);
                          if (mounted) {
                            setState(() {}); // Refresh list
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Download deleted')),
                            );
                          }
                        },
                      ),
                    const SizedBox(height: 10),
                  ],
                ),
              );
            },
          );
        },
      ),
      onTap: () => _playSong(song, queue),
    );
  }
}
