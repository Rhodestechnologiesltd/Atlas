import 'dart:ui' show Color;

/// The sizes the studio can export, and where each one goes.
class ReelSize {
  const ReelSize(this.id, this.label, this.where, this.w, this.h);
  final String id, label, where;
  final double w, h;
  double get ratio => w / h;

  static const all = [
    ReelSize('9:16', 'Story', 'TikTok · Reels · Shorts', 9, 16),
    ReelSize('4:5', 'Portrait', 'Instagram post', 4, 5),
    ReelSize('1:1', 'Square', 'Instagram · Facebook', 1, 1),
    ReelSize('16:9', 'Wide', 'YouTube · Facebook', 16, 9),
  ];
  static ReelSize of(String id) => all.firstWhere((s) => s.id == id, orElse: () => all.first);
}

Color hexColor(String hex) {
  final h = hex.replaceFirst('#', '');
  return Color(int.parse(h.length == 6 ? 'FF$h' : h, radix: 16));
}

/// A ready-made theme (backend/engine/recipes.py).
class Recipe {
  Recipe.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        category = j['category'] as String,
        vibe = j['vibe'] as String,
        clips = (j['clips'] as num).toInt(),
        beats = [for (final b in j['beats'] as List) (b as num).toInt()],
        seconds = (j['seconds'] as num).toDouble(),
        bpm = (j['bpm'] as num).toDouble(),
        title = j['title'] as String,
        titleKind = (j['title_style'] as Map)['kind'] as String? ?? 'minimal',
        titleSub = (j['title_style'] as Map)['sub'] as String? ?? '',
        titleColor = hexColor((j['title_style'] as Map)['color'] as String? ?? '#FFFFFF'),
        titleAccent = hexColor((j['title_style'] as Map)['accent'] as String? ?? '#F4C95D'),
        look = j['look'] as String,
        transition = j['transition'] as String,
        pro = j['pro'] as bool? ?? false,
        palette = [for (final c in j['palette'] as List) hexColor(c as String)],
        uses = (j['uses'] as num).toInt(),
        blurb = j['blurb'] as String? ?? '';

  final String id, name, category, vibe, title, titleKind, titleSub, look, transition, blurb;
  final int clips, uses;
  final List<int> beats;
  final double seconds, bpm;
  final Color titleColor, titleAccent;
  final bool pro;
  final List<Color> palette;

  /// Seconds each slot is on screen.
  List<double> get slotSeconds => [for (final b in beats) b * 60 / bpm];

  String get usesLabel => uses >= 1000 ? '${(uses / 1000).toStringAsFixed(uses >= 100000 ? 0 : 1)}K' : '$uses';
}

/// One of the 112 AI looks (backend/engine/looks.py).
class Look {
  Look.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String,
        group = j['group'] as String,
        scene = j['scene'] as String,
        effect = j['effect'] as String,
        palette = [for (final c in j['palette'] as List) hexColor(c as String)],
        pro = j['pro'] as bool? ?? false,
        isNew = j['new'] as bool? ?? false,
        sampleUrl = j['sample_url'] as String?;

  final String id, name, group, scene, effect;
  final String? sampleUrl; // an AI sample picture of the look, when the studio has one
  final List<Color> palette;
  final bool pro, isNew;
}

class LookCatalog {
  LookCatalog.fromJson(Map<String, dynamic> j)
      : provider = j['provider'] as String? ?? 'local',
        looks = [for (final l in j['looks'] as List) Look.fromJson((l as Map).cast<String, dynamic>())];
  final String provider; // replicate = real AI model, local = offline effects
  final List<Look> looks;
}

class PortraitStatus {
  PortraitStatus.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        status = j['status'] as String,
        progress = (j['progress'] as num).toDouble(),
        message = j['message'] as String? ?? '',
        error = j['error'] as String?,
        images = [for (final u in ((j['result'] as Map?)?['images'] as List? ?? const [])) u as String],
        selfieUrl = (j['result'] as Map?)?['selfie_url'] as String?,
        look = (j['settings'] as Map?)?['look'] as String?;

  final String id, status, message;
  final double progress;
  final String? error, selfieUrl, look;
  final List<String> images;
  bool get isDone => status == 'done';
  bool get isFailed => status == 'failed';
}

/// Plan and this month's usage (GET /api/me).
class Account {
  Account.fromJson(Map<String, dynamic> j)
      : plan = j['plan'] as String? ?? ((j['pro'] as bool? ?? false) ? 'pro' : 'free'),
        enforced = j['enforced'] as bool? ?? false,
        reelsUsed = ((j['reels'] as Map?)?['used'] as num? ?? 0).toInt(),
        reelsLimit = ((j['reels'] as Map?)?['limit'] as num?)?.toInt(),
        aiUsed = (((j['ai_images'] ?? j['portraits']) as Map?)?['used'] as num? ?? 0).toInt(),
        aiLimit = (((j['ai_images'] ?? j['portraits']) as Map?)?['limit'] as num?)?.toInt(),
        packsLeft = ((j['ai_images'] as Map?)?['packs_left'] as num? ?? 0).toInt(),
        aiProvider = j['ai_provider'] as String? ?? 'local';

  final String plan; // free | pro | studio
  final bool enforced;
  final int reelsUsed, aiUsed, packsLeft;
  final int? reelsLimit, aiLimit; // null = unlimited
  final String aiProvider;

  bool get pro => plan != 'free';
  int? get reelsLeft => reelsLimit == null ? null : (reelsLimit! - reelsUsed).clamp(0, reelsLimit!);

  /// AI pictures left this month (not counting packs).
  int? get aiLeft => aiLimit == null ? null : (aiLimit! - aiUsed).clamp(0, aiLimit!);

  /// Everything the user can still make: this month's allowance plus packs.
  int? get picturesAvailable => aiLeft == null ? null : aiLeft! + packsLeft;
}

/// A reel or portrait the user made, kept on the device for the "Your brews" list.
class Brew {
  Brew({
    required this.id,
    required this.kind,
    required this.title,
    required this.created,
    this.aspect = '9:16',
    this.posterUrl,
    this.seconds,
    this.shots,
    this.lookId,
    this.imageCount,
  });

  factory Brew.fromJson(Map<String, dynamic> j) => Brew(
        id: j['id'] as String,
        kind: j['kind'] as String,
        title: j['title'] as String,
        created: DateTime.fromMillisecondsSinceEpoch((j['created'] as num).toInt()),
        aspect: j['aspect'] as String? ?? '9:16',
        posterUrl: j['poster'] as String?,
        seconds: (j['seconds'] as num?)?.toDouble(),
        shots: (j['shots'] as num?)?.toInt(),
        lookId: j['look'] as String?,
        imageCount: (j['images'] as num?)?.toInt(),
      );

  final String id, kind, title, aspect; // kind: reel | portrait
  final DateTime created;
  final String? posterUrl, lookId;
  final double? seconds;
  final int? shots, imageCount;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'title': title,
        'created': created.millisecondsSinceEpoch,
        'aspect': aspect,
        if (posterUrl != null) 'poster': posterUrl,
        if (seconds != null) 'seconds': seconds,
        if (shots != null) 'shots': shots,
        if (lookId != null) 'look': lookId,
        if (imageCount != null) 'images': imageCount,
      };

  bool get expired => DateTime.now().difference(created).inHours >= 24; // the studio keeps files for 24 h
}
