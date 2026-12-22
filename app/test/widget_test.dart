import 'package:atlast_reels/core/models.dart';
import 'package:atlast_reels/main.dart';
import 'package:atlast_reels/ui/kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _recipe = Recipe.fromJson({
  'id': 'island-hopper', 'name': 'Island Hopper', 'category': 'Travel', 'vibe': 'energetic', 'clips': 3,
  'beats': [2, 2, 4], 'seconds': 3.87, 'bpm': 124, 'title': 'Island',
  'title_style': {'kind': 'stack', 'color': '#FFFFFF', 'accent': '#F4C95D', 'sub': 'hopper'},
  'look': 'vivid', 'transition': 'cut', 'pro': false, 'palette': ['#0E7C86', '#F4C95D'], 'uses': 24100, 'blurb': '',
});

void main() {
  test('recipe slots follow the beat', () {
    expect(_recipe.slotSeconds.first, closeTo(0.968, 0.01));
    expect(_recipe.usesLabel, '24.1K');
  });

  testWidgets('recipe art and buttons render', (tester) async {
    await tester.pumpWidget(AtlastApp(
      home: Scaffold(
        body: Column(children: [
          SizedBox(height: 200, width: 150, child: RecipeArt(recipe: _recipe)),
          TealButton(label: 'Throw into the cauldron', onTap: () {}),
        ]),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Throw into the cauldron'), findsOneWidget);
    expect(find.text('ISLAND'), findsOneWidget);
  });
}
