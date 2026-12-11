import 'package:flutter_test/flutter_test.dart';
import 'package:gasgroup/core/theme/theme_engine.dart';
import 'package:gasgroup/core/theme/theme_models.dart';
import 'package:gasgroup/core/widgets/member_appearance_picker.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Member appearance catalog & showMemberAppearancePicker', () {
    test('defines all 16 icons, 10 hex colors, and resolves icons safely', () {
      const expectedKeys = <String>{
        'directions_car',
        'person',
        'school',
        'bolt',
        'star',
        'face',
        'local_fire_department',
        'headphones',
        'local_cafe',
        'sports_esports',
        'sports_soccer',
        'pedal_bike',
        'rocket_launch',
        'favorite',
        'workspace_premium',
        'pets',
      };

      expect(kMemberAvatarIcons.length, 16);
      expect(kMemberAvatarIcons.keys.toSet(), expectedKeys);
      for (final entry in kMemberAvatarIcons.entries) {
        expect(entry.value.labelEs.trim(), isNotEmpty);
        expect(resolveMemberAvatarIcon(entry.key), entry.value.icon);
      }

      expect(resolveMemberAvatarIcon('unknown_key'), Icons.person_rounded);

      expect(kMemberColorPalette, hasLength(10));
      for (final hex in kMemberColorPalette) {
        expect(hex, matches(RegExp(r'^#[0-9A-F]{6}$')));
      }
    });

    testWidgets(
      'opens bottom sheet, previews live changes, and returns picked color & icon',
      (tester) async {
        ({String colorHex, String avatarIcon})? picked;

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeEngine.buildTheme(
              colorTheme: AppColorTheme.minimal,
              displayMode: AppDisplayMode.light,
              platformBrightness: Brightness.light,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async {
                      picked = await showMemberAppearancePicker(
                        context,
                        initialColorHex: '#2563EB',
                        initialIconKey: 'directions_car',
                      );
                    },
                    child: const Text('Abrir selector'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir selector'));
        await tester.pumpAndSettle();

        expect(find.text('Elige icono y color'), findsOneWidget);
        expect(find.text('Vista previa · Coche'), findsOneWidget);

        // All 10 color swatches and 16 icon tiles are present.
        for (final hex in kMemberColorPalette) {
          expect(
            find.byKey(ValueKey('appearance_color_$hex')),
            findsOneWidget,
          );
        }
        for (final iconKey in kMemberAvatarIcons.keys) {
          expect(
            find.byKey(ValueKey('appearance_icon_$iconKey')),
            findsOneWidget,
          );
        }

        await tester.tap(find.byKey(const ValueKey('appearance_color_#F97316')));
        await tester.pumpAndSettle();

        final rocketTile = find.byKey(
          const ValueKey('appearance_icon_rocket_launch'),
        );
        await tester.ensureVisible(rocketTile);
        await tester.tap(rocketTile);
        await tester.pumpAndSettle();

        expect(find.text('Vista previa · Cohete'), findsOneWidget);

        final applyBtn = find.byKey(const ValueKey('appearance_picker_apply'));
        await tester.ensureVisible(applyBtn);
        await tester.tap(applyBtn);
        await tester.pumpAndSettle();

        expect(picked, (colorHex: '#F97316', avatarIcon: 'rocket_launch'));
      },
    );
  });
}
