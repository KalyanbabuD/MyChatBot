import 'package:flutter/material.dart';
import '../../services/music_api_service.dart';
import '../../services/audio_manager.dart';
import '../../models/song_model.dart';
import '../../utils/app_theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'search_screen.dart';
import 'library_screen.dart';
import 'mini_player.dart';
import 'full_player_screen.dart';

class MusicHomeScreen extends StatefulWidget {
  const MusicHomeScreen({super.key});

  @override
  State<MusicHomeScreen> createState() => _MusicHomeScreenState();
}

class _MusicHomeScreenState extends State<MusicHomeScreen> {
  final MusicApiService _apiService = MusicApiService();
  
  bool _isLoading = true;
  List<SongModel> _trendingSongs = [];
  List<SongModel> _teluguSongs = [];
  List<SongModel> _hindiSongs = [];

  // Static Categories
  final List<Map<String, String>> _categories = [
    {'title': 'Trending', 'query': 'Latest Trending Songs ${DateTime.now().year}', 'color': '0xFF3E4E88'},
    {'title': 'Tollywood', 'query': 'Latest Telugu Songs ${DateTime.now().year}', 'color': '0xFFE94560'},
    {'title': 'Bollywood', 'query': 'Latest Hindi Songs ${DateTime.now().year}', 'color': '0xFFF39C12'},
    {'title': 'Lofi Beats', 'query': 'Lofi Hip Hop Radio', 'color': '0xFF27AE60'},
    {'title': 'Top 50 India', 'query': 'Top 50 Songs India', 'color': '0xFF8E44AD'},
    {'title': 'Romantic', 'query': 'Romantic Hits Telugu Hindi', 'color': '0xFFD35400'},
    {'title': 'Party Mix', 'query': 'Party Mashup ${DateTime.now().year}', 'color': '0xFF2C3E50'},
    {'title': 'Devotional', 'query': 'Peaceful Devotional Songs', 'color': '0xFF16A085'},
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final data = await _apiService.getHomeData();
    if (mounted) {
      setState(() {
        _trendingSongs = data['trending'] ?? [];
        _teluguSongs = data['telugu'] ?? [];
        _hindiSongs = data['hindi'] ?? [];
        _isLoading = false;
      });
    }
  }

  void _playSong(SongModel song, List<SongModel> queue) async {
    await AudioManager().playSong(song, queue: queue);
    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const FullPlayerScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D15),
      body: Stack(
        children: [
          _isLoading 
            ? const Center(child: CircularProgressIndicator(color: AppTheme.accentIndigo))
            : RefreshIndicator(
                onRefresh: _loadData,
                color: AppTheme.accentIndigo,
                child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTransparentHeader(),
                        _buildSectionHeader('Trending Now'),
                        _buildHorizontalList(_trendingSongs),
                        
                        _buildSectionHeader('Telugu Hits'),
                        _buildHorizontalList(_teluguSongs),

                        _buildSectionHeader('Hindi Hits'),
                        _buildHorizontalList(_hindiSongs),

                        _buildSectionHeader('Categories'),
                        _buildCategoriesGrid(),
                        
                        const SizedBox(height: 120), // Padding for mini player
                      ],
                    ),
                  ),
              ),
          // Mini Player
          const Positioned(
            left: 12,
            right: 12,
            bottom: 30,
            child: FloatingMusicPlayer(),
          ),
        ],
      ),
    );
  }

  Widget _buildTransparentHeader() {
    return AppBar(
      title: const Text('My Music', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
      backgroundColor: Colors.transparent,
      elevation: 0,
      automaticallyImplyLeading: true,
      actions: [
        /*
        IconButton(
          icon: const Icon(Icons.info_outline, color: Colors.greenAccent),
          tooltip: 'Diagnose Network',
          onPressed: () => AudioManager().diagnoseNetwork(),
        ),
        IconButton(
          icon: const Icon(Icons.video_library, color: Colors.blueAccent),
          tooltip: 'Test YouTube Stream',
          onPressed: () => AudioManager().playYoutubeTest(),
        ),
        IconButton(
          icon: const Icon(Icons.bug_report, color: Colors.orangeAccent),
          tooltip: 'Test Audio Engine',
          onPressed: () => AudioManager().playStaticTest(),
        ),
        */
        IconButton(
          icon: const Icon(Icons.search, color: Colors.white),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen())),
        ),
        IconButton(
          icon: const Icon(Icons.library_music, color: Colors.white),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LibraryScreen())),
        )
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
      child: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildHorizontalList(List<SongModel> items) {
    if (items.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 220,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final song = items[index];

          return GestureDetector(
            onTap: () => _playSong(song, items),
            child: Container(
              width: 150,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: CachedNetworkImage(
                      imageUrl: song.image,
                      width: 150,
                      height: 150,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => Container(
                        color: Colors.white10,
                        child: const Icon(Icons.music_note, color: Colors.white54),
                      ),
                      errorWidget: (context, url, error) => Container(
                        color: Colors.white10,
                        child: const Icon(Icons.error, color: Colors.white54),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    song.title,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    song.subtitle,
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCategoriesGrid() {
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 2.8,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: _categories.length,
      itemBuilder: (context, index) {
        final cat = _categories[index];

        return GestureDetector(
          onTap: () {
            // Navigator to search screen with this query
            Navigator.push(context, MaterialPageRoute(builder: (_) => SearchScreen(initialQuery: cat['query'])));
          },
          child: Container(
            decoration: BoxDecoration(
              color: Color(int.parse(cat['color']!)),
              borderRadius: BorderRadius.circular(15),
              boxShadow: [
                BoxShadow(
                  color: Color(int.parse(cat['color']!)).withOpacity(0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                )
              ],
            ),
            child: Center(
              child: Text(
                cat['title']!,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
      },
    );
  }
}
