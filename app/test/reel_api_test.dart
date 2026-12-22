import 'package:atlast_reels/core/reel_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a finished reel from the backend', () {
    final s = ReelStatus.fromJson({
      'id': 'a1b2c3d4-0000-4000-8000-000000000000',
      'status': 'done',
      'stage': 'done',
      'progress': 1.0,
      'message': 'Your reel is ready',
      'error': null,
      'result': {
        'duration': 15.48,
        'video_url': '/api/reels/a1b2/video',
        'poster_url': '/api/reels/a1b2/poster',
        'summary': {
          'uploaded': 10, 'used': 8, 'duplicates_removed': 2, 'weak_skipped': 0, 'brightened': 7,
          'color_corrected': 11, 'cuts': 10, 'bpm': 124, 'duration': 15.48, 'music': 'generated',
        },
      },
    });
    expect(s.isDone, isTrue);
    expect(s.summary!.used, 8);
    expect(s.summary!.ownSong, isFalse);
    expect(s.videoPath, '/api/reels/a1b2/video');
  });

  test('parses a job still in progress', () {
    final s = ReelStatus.fromJson(
        {'id': 'x', 'status': 'working', 'stage': 'rendering', 'progress': 0.5, 'message': 'Shot 3/9', 'result': null});
    expect(s.isDone, isFalse);
    expect(s.summary, isNull);
  });
}
