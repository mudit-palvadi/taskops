import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/ui/theme.dart';
import 'package:player/ui/tokens.dart';
import 'package:player/ui/widgets/arcade_button.dart';
import 'package:player/ui/widgets/astronaut_avatar.dart';
import 'package:player/ui/widgets/console_panel.dart';
import 'package:player/ui/widgets/crewmate_avatar.dart';
import 'package:player/ui/widgets/sprite_asset.dart';
import 'package:player/ui/widgets/starfield_background.dart';
import 'package:player/ui/widgets/status_pill.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: buildAppTheme(),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  testWidgets('ConsolePanel uses the panel surface, hard border and shadow', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const ConsolePanel(accent: OpsColors.cyan, child: Text('Panel body')),
      ),
    );

    final decorated = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(ConsolePanel),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final decoration = decorated.decoration as BoxDecoration;
    final border = decoration.border! as Border;

    expect(decoration.color, OpsColors.panel);
    expect(decoration.borderRadius, BorderRadius.circular(OpsRadii.panel));
    expect(border.top.color, OpsColors.outline);
    expect(border.top.width, OpsRadii.outlineWidth);
    expect(border.left.color, OpsColors.outline);
    expect(border.left.width, OpsRadii.outlineWidth);
    expect(decoration.boxShadow, hasLength(1));
    expect(decoration.boxShadow!.single.offset, const Offset(0, 6));
    expect(decoration.boxShadow!.single.blurRadius, 0);
    expect(decoration.boxShadow!.single.color, OpsColors.shadow);
    expect(
      tester
          .widgetList<ColoredBox>(
            find.descendant(
              of: find.byType(ConsolePanel),
              matching: find.byType(ColoredBox),
            ),
          )
          .where((strip) => strip.color == OpsColors.cyan),
      hasLength(1),
    );
    expect(find.text('Panel body'), findsOneWidget);
  });

  testWidgets('StatusPill renders its label verbatim with one semantics node', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(const StatusPill(label: 'Gate', variant: StatusPillVariant.gate)),
    );

    expect(find.text('Gate'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    expect(find.bySemanticsLabel('Gate'), findsOneWidget);

    final decorated = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(StatusPill),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final decoration = decorated.decoration as BoxDecoration;
    expect(decoration.color, OpsColors.raised);
    expect(decoration.borderRadius, BorderRadius.circular(OpsRadii.pill));
    expect((decoration.border! as Border).top.width, 2.5);
    expect(tester.widget<Text>(find.text('Gate')).style?.color, OpsColors.text);

    await tester.pumpWidget(
      _host(
        const StatusPill(label: 'Shield', variant: StatusPillVariant.shield),
      ),
    );
    final shield = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(StatusPill),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect((shield.decoration as BoxDecoration).color, OpsColors.yellow);
    expect(
      tester.widget<Text>(find.text('Shield')).style?.color,
      OpsColors.outline,
    );

    await tester.pumpWidget(
      _host(const StatusPill(label: 'YOU', variant: StatusPillVariant.you)),
    );
    final you = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(StatusPill),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect((you.decoration as BoxDecoration).color, OpsColors.purple);
    expect(tester.widget<Text>(find.text('YOU')).style?.color, OpsColors.text);

    handle.dispose();
  });

  testWidgets(
    'ArcadeButton travels and keeps the wrapped FilledButton tappable',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          ArcadeButton(
            child: FilledButton(
              onPressed: () => taps++,
              child: const Text('Go'),
            ),
          ),
        ),
      );

      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsNothing);

      final restTop = tester.getTopLeft(find.byType(FilledButton));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(FilledButton)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));

      final pressedTop = tester.getTopLeft(find.byType(FilledButton));
      expect(
        pressedTop.dy - restTop.dy,
        moreOrLessEquals(OpsRadii.pressedTravel, epsilon: 0.01),
      );

      await gesture.up();
      await tester.pumpAndSettle();

      expect(taps, 1);
      final releasedTop = tester.getTopLeft(find.byType(FilledButton));
      expect(releasedTop.dy, moreOrLessEquals(restTop.dy, epsilon: 0.01));
    },
  );

  testWidgets('CrewmateAvatar paints at each size without throwing', (
    tester,
  ) async {
    for (final size in [24.0, 40.0, 56.0]) {
      await tester.pumpWidget(
        _host(
          CrewmateAvatar(
            size: size,
            teamColor: OpsColors.blue,
            badge: size == 56,
            imposter: size == 40,
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(CrewmateAvatar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CrewmateAvatar),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets(
    'StarfieldBackground is static and uses a non-repainting painter',
    (tester) async {
      await tester.pumpWidget(
        _host(const StarfieldBackground(child: Text('stars'))),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('stars'), findsOneWidget);

      final paint = tester.widget<CustomPaint>(
        find
            .descendant(
              of: find.byType(StarfieldBackground),
              matching: find.byType(CustomPaint),
            )
            .first,
      );
      final painter = paint.painter!;
      expect(painter, isA<StarfieldPainter>());
      expect(painter.shouldRepaint(const StarfieldPainter()), isFalse);
    },
  );

  testWidgets('SpriteAsset keeps pixels sharp and falls back on missing art', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const SpriteAsset('assets/sprites/not-there.png', size: 32)),
    );

    final image = tester.widget<Image>(
      find.descendant(
        of: find.byType(SpriteAsset),
        matching: find.byType(Image),
      ),
    );
    expect(image.filterQuality, FilterQuality.none);
    expect(tester.takeException(), isNull);

    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.broken_image_outlined), findsOneWidget);
  });

  testWidgets('AstronautAvatar picks a sprite from the team hue', (
    tester,
  ) async {
    const cases = <(Color, String)>[
      (OpsColors.pink, 'assets/sprites/astronaut_lyra.png'),
      (OpsColors.orange, 'assets/sprites/astronaut_rex.png'),
      (OpsColors.cyan, 'assets/sprites/astronaut_nova.png'),
      (OpsColors.blue, 'assets/sprites/astronaut_kai.png'),
    ];

    for (final (color, asset) in cases) {
      await tester.pumpWidget(
        _host(AstronautAvatar(teamColor: color, size: 40)),
      );
      final image = tester.widget<Image>(
        find.descendant(
          of: find.byType(AstronautAvatar),
          matching: find.byType(Image),
        ),
      );
      expect((image.image as AssetImage).assetName, asset);
    }

    await tester.pumpWidget(
      _host(
        const AstronautAvatar(
          teamColor: OpsColors.cyan,
          imposter: true,
          size: 40,
        ),
      ),
    );
    final imposter = tester.widget<Image>(
      find.descendant(
        of: find.byType(AstronautAvatar),
        matching: find.byType(Image),
      ),
    );
    expect(
      (imposter.image as AssetImage).assetName,
      'assets/sprites/astronaut_imposter.png',
    );
  });

  test('Theme pins every M3 slot used by the console', () {
    final theme = buildAppTheme();
    final scheme = theme.colorScheme;

    expect(scheme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, Colors.transparent);
    expect(scheme.surface, OpsColors.space);
    expect(scheme.surfaceContainerLow, OpsColors.panel);
    expect(scheme.surfaceContainer, OpsColors.raised);
    expect(scheme.surfaceContainerHigh, OpsColors.raised);
    expect(scheme.surfaceContainerHighest, OpsColors.raised);

    expect(scheme.primary, OpsColors.cyan);
    expect(scheme.onPrimary, OpsColors.outline);
    expect(scheme.primaryContainer, OpsColors.cyanDim);
    expect(scheme.onPrimaryContainer, OpsColors.text);
    expect(scheme.secondary, OpsColors.yellow);
    expect(scheme.onSecondary, OpsColors.outline);
    expect(scheme.secondaryContainer, OpsColors.yellowDim);
    expect(scheme.onSecondaryContainer, OpsColors.text);
    expect(scheme.tertiary, OpsColors.purple);
    expect(scheme.onTertiary, OpsColors.text);
    expect(scheme.tertiaryContainer, OpsColors.purpleDim);
    expect(scheme.onTertiaryContainer, OpsColors.text);
    expect(scheme.error, OpsColors.red);
    expect(scheme.onError, OpsColors.text);
    expect(scheme.errorContainer, OpsColors.redDim);
    expect(scheme.onErrorContainer, OpsColors.redText);
    expect(scheme.onSurface, OpsColors.text);
    expect(scheme.onSurfaceVariant, OpsColors.muted);
    expect(scheme.outline, OpsColors.bevel);
    expect(scheme.outlineVariant, OpsColors.outlineVariant);

    expect(AppTokens.seed, OpsColors.cyan);
    expect(AppTokens.radius, 24);
    expect(AppTokens.gutter, 16);

    final card = theme.cardTheme;
    expect(card.color, OpsColors.panel);
    expect(card.elevation, 0);
    final cardShape = card.shape! as RoundedRectangleBorder;
    expect(cardShape.borderRadius, BorderRadius.circular(OpsRadii.panel));
    expect(cardShape.side.width, OpsRadii.outlineWidth);
    expect(cardShape.side.color, OpsColors.outline);

    expect(theme.progressIndicatorTheme.color, OpsColors.cyan);
    expect(theme.dividerTheme.thickness, 1.5);

    expect(OpsType.displayLarge.fontFamily, OpsType.displayFamily);
    expect(OpsType.displayLarge.fontVariations!.single.value, 700);
    expect(OpsType.titleLarge.fontVariations!.single.value, 600);
    expect(OpsType.labelLarge.letterSpacing, 1.0);
    expect(OpsType.bodyLarge.fontFamily, isNull);
    expect(OpsType.timer.fontFamily, OpsType.monoFamily);
    expect(OpsType.timer.fontSize, inInclusiveRange(28, 32));
    expect(OpsType.code.letterSpacing, 6);
  });
}
