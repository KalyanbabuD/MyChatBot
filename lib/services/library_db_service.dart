import 'package:hive_flutter/hive_flutter.dart';
import 'dart:io';
import 'package:uuid/uuid.dart';
import '../models/song_model.dart'; // Ensure correct path based on your folder structure

class LibraryDbService {
  static const String favoritesBoxName = 'favoritesBox';
  static const String downloadsBoxName = 'downloadsBox';
  static const String playlistsBoxName = 'playlistsBox';

  static final LibraryDbService _instance = LibraryDbService._internal();

  factory LibraryDbService() => _instance;

  LibraryDbService._internal();

  late Box _favoritesBox;
  late Box _downloadsBox;
  late Box _playlistsBox;

  Future<void> init() async {
    await Hive.initFlutter();
    
    _favoritesBox = await Hive.openBox(favoritesBoxName);
    _downloadsBox = await Hive.openBox(downloadsBoxName);
    _playlistsBox = await Hive.openBox(playlistsBoxName);
  }

  // ==== FAVORITES ====
  
  List<SongModel> getFavorites() {
    final List<dynamic> rawList = _favoritesBox.values.toList();
    return rawList.map((e) => SongModel.fromMap(Map<String, dynamic>.from(e))).toList();
  }

  bool isFavorite(String songId) {
    return _favoritesBox.containsKey(songId);
  }

  Future<void> toggleFavorite(SongModel song) async {
    if (isFavorite(song.id)) {
      await _favoritesBox.delete(song.id);
    } else {
      await _favoritesBox.put(song.id, song.toJson());
    }
  }

  // ==== DOWNLOADS ====
  
  List<SongModel> getDownloads() {
    final List<dynamic> rawList = _downloadsBox.values.toList();
    return rawList.map((e) => SongModel.fromMap(Map<String, dynamic>.from(e))).toList();
  }

  List<Map<String, dynamic>> getRawDownloads() {
    final List<dynamic> rawList = _downloadsBox.values.toList();
    return rawList.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  bool isDownloaded(String songId) {
    return _downloadsBox.containsKey(songId);
  }

  Future<void> saveDownload(SongModel song, String localPath) async {
    final Map<String, dynamic> data = song.toJson();
    data['localPath'] = localPath; // We inject local path so player knows where to load it from
    await _downloadsBox.put(song.id, data);
  }

  Future<void> removeDownload(String songId) async {
    // Also try to delete the physical file
    final data = _downloadsBox.get(songId);
    if (data != null && data is Map) {
      final path = data['localPath'];
      if (path != null) {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
          print("Deleted local file: $path");
        }
      }
    }
    await _downloadsBox.delete(songId);
  }

  // ==== PLAYLISTS ====
  
  /// A Playlist will be stored as:
  /// { 'id': 'uuid-1234', 'name': 'My Workout', 'songs': [ {song json}, {song json} ] }
  
  List<Map<String, dynamic>> getPlaylists() {
    final List<dynamic> rawList = _playlistsBox.values.toList();
    return rawList.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> createPlaylist(String name) async {
    final String id = const Uuid().v4();
    final Map<String, dynamic> newPlaylist = {
      'id': id,
      'name': name,
      'songs': [],
    };
    await _playlistsBox.put(id, newPlaylist);
  }

  Future<void> deletePlaylist(String id) async {
    await _playlistsBox.delete(id);
  }

  Future<void> addSongToPlaylist(String playlistId, SongModel song) async {
    final Map<dynamic, dynamic>? playlistRaw = _playlistsBox.get(playlistId);
    if (playlistRaw != null) {
      final Map<String, dynamic> playlist = Map<String, dynamic>.from(playlistRaw);
      List<dynamic> songs = List.from(playlist['songs'] ?? []);
      
      // Check if already exists
      if (!songs.any((element) => element['id'] == song.id)) {
        songs.add(song.toJson());
        playlist['songs'] = songs;
        await _playlistsBox.put(playlistId, playlist);
      }
    }
  }

  Future<void> removeSongFromPlaylist(String playlistId, String songId) async {
    final Map<dynamic, dynamic>? playlistRaw = _playlistsBox.get(playlistId);
    if (playlistRaw != null) {
      final Map<String, dynamic> playlist = Map<String, dynamic>.from(playlistRaw);
      List<dynamic> songs = List.from(playlist['songs'] ?? []);
      
      songs.removeWhere((element) => element['id'] == songId);
      
      playlist['songs'] = songs;
      await _playlistsBox.put(playlistId, playlist);
    }
  }
}
