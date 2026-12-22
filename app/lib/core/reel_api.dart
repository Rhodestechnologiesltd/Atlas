import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import 'config.dart';
import 'models.dart';

export 'models.dart';

class Vibe {
  const Vibe(this.id, this.label, this.blurb);
  final String id, label, blurb;

  static const all = [
    Vibe('energetic', 'Energetic', 'Fast cuts on every beat'),
    Vibe('chill', 'Chill', 'Smooth fades, laid-back groove'),
    Vibe('cinematic', 'Cinematic', 'Slow, wide and dramatic'),
  ];
}

/// Tweaks for one photo or video, added to the reel-wide settings.
class ItemEdit {
  ItemEdit({this.light, this.brightness = 0, this.contrast = 0, this.saturation = 0, this.warmth = 0});

  factory ItemEdit.fromJson(Map<String, dynamic> j) {
    double d(String k) => (j[k] as num? ?? 0).toDouble();
    return ItemEdit(
        light: j['light'] as String?,
        brightness: d('brightness'),
        contrast: d('contrast'),
        saturation: d('saturation'),
        warmth: d('warmth'));
  }

  String? light; // null = same as the reel
  double brightness, contrast, saturation, warmth;

  bool get isEmpty => light == null && brightness == 0 && contrast == 0 && saturation == 0 && warmth == 0;

  ItemEdit copy() => ItemEdit.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        if (light != null) 'light': light,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'warmth': warmth,
      };
}

/// The user's choices on top of the automatic edit. Mirrors backend/engine/edits.py.
class EditOptions {
  EditOptions({
    this.light = 'auto',
    this.look = 'none',
    this.brightness = 0,
    this.contrast = 0,
    this.saturation = 0,
    this.warmth = 0,
    this.denoise = true,
    this.stabilize = false,
    this.order = 'smart',
    List<int>? manualOrder,
    Map<int, ItemEdit>? perItem,
  })  : manualOrder = manualOrder ?? [],
        perItem = perItem ?? {};

  factory EditOptions.fromJson(Map<String, dynamic>? j) {
    if (j == null) return EditOptions();
    double d(String k) => (j[k] as num? ?? 0).toDouble();
    return EditOptions(
      light: j['light'] as String? ?? 'auto',
      look: j['look'] as String? ?? 'none',
      brightness: d('brightness'),
      contrast: d('contrast'),
      saturation: d('saturation'),
      warmth: d('warmth'),
      denoise: j['denoise'] as bool? ?? true,
      stabilize: j['stabilize'] as bool? ?? false,
      order: j['order'] as String? ?? 'smart',
      manualOrder: [for (final n in (j['manual_order'] as List? ?? const [])) (n as num).toInt()],
      perItem: {
        for (final e in ((j['per_item'] as Map?) ?? const {}).entries)
          int.parse('${e.key}'): ItemEdit.fromJson((e.value as Map).cast<String, dynamic>())
      },
    );
  }

  String light, look, order;
  double brightness, contrast, saturation, warmth;
  bool denoise, stabilize;
  List<int> manualOrder;
  Map<int, ItemEdit> perItem;

  EditOptions copy() => EditOptions.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'light': light,
        'look': look,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'warmth': warmth,
        'denoise': denoise,
        'stabilize': stabilize,
        'order': order,
        'manual_order': manualOrder,
        'per_item': {
          for (final e in perItem.entries)
            if (!e.value.isEmpty) '${e.key}': e.value.toJson()
        },
      };
}

/// Everything needed to make (or remake) a reel.
class ReelSettings {
  ReelSettings(
      {required this.vibe,
      required this.seconds,
      this.title,
      this.songPath,
      EditOptions? edit,
      this.aspect = '9:16',
      this.recipe})
      : edit = edit ?? EditOptions();

  String vibe;
  int seconds;
  String aspect; // 9:16 | 4:5 | 1:1 | 16:9
  Recipe? recipe; // a ready-made theme: files fill its slots in order
  String? title;
  String? songPath; // local file, only for the first upload
  EditOptions edit;
}

class PickedMedia {
  const PickedMedia({required this.path, required this.name, required this.isVideo});
  final String path;
  final String name;
  final bool isVideo;
}

class ReelSummary {
  ReelSummary.fromJson(Map<String, dynamic> j)
      : uploaded = j['uploaded'] as int,
        used = j['used'] as int,
        duplicatesRemoved = j['duplicates_removed'] as int,
        weakSkipped = j['weak_skipped'] as int,
        brightened = j['brightened'] as int,
        colorCorrected = j['color_corrected'] as int,
        cuts = j['cuts'] as int,
        bpm = (j['bpm'] as num).toDouble(),
        duration = (j['duration'] as num).toDouble(),
        ownSong = j['music'] == 'upload',
        leftOut = j['left_out'] as int? ?? 0,
        aspect = j['aspect'] as String? ?? '9:16',
        recipe = j['recipe'] as String?,
        lighting = {
          for (final e in ((j['lighting'] as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt()
        };

  final int uploaded, used, duplicatesRemoved, weakSkipped, brightened, colorCorrected, cuts, leftOut;
  final Map<String, int> lighting;
  final double bpm, duration;
  final bool ownSong;
  final String aspect;
  final String? recipe;
}

class ReelStatus {
  ReelStatus.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        status = j['status'] as String,
        stage = j['stage'] as String,
        progress = (j['progress'] as num).toDouble(),
        message = j['message'] as String? ?? '',
        error = j['error'] as String?,
        summary = j['result'] == null
            ? null
            : ReelSummary.fromJson((j['result'] as Map<String, dynamic>)['summary'] as Map<String, dynamic>),
        videoPath = (j['result'] as Map<String, dynamic>?)?['video_url'] as String?,
        posterPath = (j['result'] as Map<String, dynamic>?)?['poster_url'] as String?,
        edit = EditOptions.fromJson((j['settings'] as Map<String, dynamic>?)?['edit'] as Map<String, dynamic>?),
        hasSong = (j['settings'] as Map<String, dynamic>?)?['has_song'] as bool? ?? false,
        aspect = (j['settings'] as Map<String, dynamic>?)?['aspect'] as String? ?? '9:16',
        recipe = (j['settings'] as Map<String, dynamic>?)?['recipe'] as String?,
        title = (j['settings'] as Map<String, dynamic>?)?['title'] as String?,
        currentItem = (j['current_item'] as num?)?.toInt(),
        previews = [
          for (final p in (j['previews'] as List? ?? const []))
            ShotPreview((p['shot'] as num).toInt(), (p['item'] as num?)?.toInt(), p['light'] as String?)
        ];

  final EditOptions edit;
  final bool hasSong;
  final String aspect;
  final String? recipe, title;
  final int? currentItem; // upload index being worked on
  final List<ShotPreview> previews; // finished shots, in order
  final String id, status, stage, message;
  final double progress;
  final String? error, videoPath, posterPath;
  final ReelSummary? summary;

  bool get isDone => status == 'done';
  bool get isFailed => status == 'failed';
}

class ShotPreview {
  const ShotPreview(this.shot, this.item, this.light);
  final int shot;
  final int? item;
  final String? light;
}

class ReelApiException implements Exception {
  ReelApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  /// The free plan does not cover this: show the Pro screen.
  bool get needsPro => statusCode == 402;
  @override
  String toString() => message;
}

/// Talks to the Reel Studio backend (backend/app/main.py).
class ReelApi {
  ReelApi()
      : _dio = Dio(BaseOptions(
          baseUrl: Config.apiBase,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          headers: {if (Config.apiKey.isNotEmpty) 'X-Api-Key': Config.apiKey},
        )) {
    _dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) async {
      final extra = await authHeaders?.call();
      if (extra != null) o.headers.addAll(extra);
      h.next(o);
    }));
  }

  /// Set by the session: the device id, and the signed-in user's token when there is one.
  static Future<Map<String, String>> Function()? authHeaders;

  final Dio _dio;

  String url(String path) => '${Config.apiBase}$path';

  String previewUrl(String jobId, int shot) => url('/api/reels/$jobId/preview/$shot');

  /// Uploads everything in one multipart request. [onUpload] gets 0..1.
  Future<String> createReel({
    required List<PickedMedia> media,
    required String vibe,
    required int seconds,
    String? title,
    String? songPath,
    EditOptions? edit,
    String aspect = '9:16',
    String? recipe,
    CancelToken? cancel,
    void Function(double)? onUpload,
  }) async {
    final form = FormData.fromMap({
      'edit': jsonEncode((edit ?? EditOptions()).toJson()),
      'aspect': aspect,
      if (recipe != null) 'recipe': recipe,
      'vibe': vibe,
      'seconds': '$seconds',
      'title': title ?? '',
      'files': [for (final m in media) await MultipartFile.fromFile(m.path, filename: m.name)],
      if (songPath != null) 'song': await MultipartFile.fromFile(songPath, filename: songPath.split('/').last),
    });
    try {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/reels',
        data: form,
        cancelToken: cancel,
        options: Options(sendTimeout: const Duration(minutes: 30)),
        onSendProgress: (sent, total) {
          if (total > 0) onUpload?.call(sent / total);
        },
      );
      return res.data!['id'] as String;
    } on DioException catch (e) {
      throw _error(e);
    }
  }

  /// The same reel re-framed for another app (4:5, 1:1, 16:9). Nothing is uploaded again.
  Future<String> export(String id, String aspect) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>('/api/reels/$id/export', data: {'aspect': aspect});
      return res.data!['id'] as String;
    } on DioException catch (e) {
      throw _error(e);
    }
  }

  Future<List<Recipe>> recipes() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/api/recipes');
      return [for (final r in res.data!['recipes'] as List) Recipe.fromJson((r as Map).cast<String, dynamic>())];
    } on DioException catch (e) {
      throw _error(e);
    }
  }

  Future<LookCatalog> looks() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/api/looks');
      return LookCatalog.fromJson(res.data!);
    } on DioException catch (e) {
      throw _error(e);
    }
  }

  Future<Account> me() async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/api/me');
      return Account.fromJson(res.data!);
    } on DioException catch (e) {
      throw _error(e);
    }
  }

  /// Uploads a selfie for an AI look. [consent]: it is the user's photo, or they are the child's parent.
  Future<String> createPortrait(
      {required String selfiePath, required String look, required int count, required bool consent}) async {
    final form = FormData.fromMap({
      'look': look,
      'count': '$count',
      'consent': '$consent',
      'selfie': await MultipartFile.fromFile(selfiePath, filename: selfiePath.split('/').last),
    });
    try {
      final res = await _dio.post<Map<String, dynamic>>('/api/portraits', data: form);
      return res.data!['id'] as String;
    } on DioException catch (e) {
      throw _error(e);
    }
  }

  Future<PortraitStatus> portrait(String id) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/api/portraits/$id');
      return PortraitStatus.fromJson(res.data!);
    } on DioException catch (e) {
      throw _error(e);
    }
  }

  Stream<PortraitStatus> watchPortrait(String id) async* {
    var misses = 0;
    while (true) {
      try {
        final s = await portrait(id);
        misses = 0;
        yield s;
        if (s.isDone || s.isFailed) return;
      } on ReelApiException {
        if (++misses > 20) rethrow;
      }
      await Future<void>.delayed(const Duration(milliseconds: 900));
    }
  }

  /// Downloads any file from the studio (an AI look image, a reel) to [dest].
  Future<void> downloadUrl(String path, String dest) => _dio.download(url(path), dest);

  /// A new version from the same uploads, with new choices. Nothing is uploaded again.
  Future<String> remix(String id, ReelSettings s, {required bool useSong}) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>('/api/reels/$id/remix', data: {
        'vibe': s.vibe,
        'seconds': s.seconds,
        'title': s.title ?? '',
        'use_song': useSong,
        'edit': s.edit.toJson(),
      });
      return res.data!['id'] as String;
    } on DioException catch (e) {
      throw _error(e);
    }
  }

  Future<ReelStatus> status(String id) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/api/reels/$id');
      return ReelStatus.fromJson(res.data!);
    } on DioException catch (e) {
      throw _error(e);
    }
  }

  /// Polls until the reel is done or failed. Survives brief network drops.
  Stream<ReelStatus> watch(String id, {Duration every = const Duration(milliseconds: 900)}) async* {
    var misses = 0;
    while (true) {
      try {
        final s = await status(id);
        misses = 0;
        yield s;
        if (s.isDone || s.isFailed) return;
      } on ReelApiException {
        if (++misses > 20) rethrow; // ~20 s without the server
      }
      await Future<void>.delayed(every);
    }
  }

  /// Downloads the finished MP4 to [dest] (for saving and sharing).
  Future<void> download(String videoPath, String dest, {void Function(double)? onProgress}) async {
    await _dio.download(url(videoPath), dest, onReceiveProgress: (r, t) {
      if (t > 0) onProgress?.call(r / t);
    });
  }

  static ReelApiException _error(DioException e) =>
      ReelApiException(_explain(e), statusCode: e.response?.statusCode);

  static String _explain(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['detail'] is String) return data['detail'] as String;
    return switch (e.type) {
      DioExceptionType.connectionTimeout || DioExceptionType.connectionError =>
        "Can't reach the AtLast studio. Check your connection.",
      DioExceptionType.cancel => 'Cancelled',
      _ => 'Something went wrong (${e.response?.statusCode ?? e.type.name}).',
    };
  }
}
