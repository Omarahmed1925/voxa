import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_palette.dart';

/// Spec 012 AC23-26: the native launch screens are the splash's first frame
/// (paper and the 16dp dot on the window center), in light and dark, with
/// colors that equal `AppPalette`. iOS cannot be run on this host, so its
/// files are checked here.
const _res = 'android/app/src/main/res';
const _ios = 'ios/Runner';

String _read(String path) => File(path).readAsStringSync();

String _hex(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

String? _color(String xml, String name) =>
    RegExp('<color name="$name">(#[0-9A-Fa-f]{6})</color>')
        .firstMatch(xml)
        ?.group(1)
        ?.toUpperCase();

/// The `<style name="[name]">` block of a styles file.
String _style(String xml, String name) =>
    RegExp(
      '<style name="$name"[^>]*>(.*?)</style>',
      dotAll: true,
    ).firstMatch(xml)?.group(1) ??
    '';

String? _item(String style, String name) =>
    RegExp('<item name="$name">([^<]*)</item>').firstMatch(style)?.group(1);

void main() {
  group('Android', () {
    test('splash colors equal AppPalette surface and primary', () {
      final light = _read('$_res/values/colors.xml');
      final night = _read('$_res/values-night/colors.xml');
      expect(_color(light, 'splash_paper'), _hex(AppPalette.light.surface));
      expect(_color(light, 'splash_dot'), _hex(AppPalette.light.primary));
      expect(_color(night, 'splash_paper'), _hex(AppPalette.dark.surface));
      expect(_color(night, 'splash_dot'), _hex(AppPalette.dark.primary));
    });

    test('launch backgrounds are paper, never white or black', () {
      for (final dir in ['drawable', 'drawable-v21']) {
        final xml = _read('$_res/$dir/launch_background.xml');
        expect(xml, contains('@color/splash_paper'), reason: dir);
        expect(xml, isNot(contains('@android:color/white')), reason: dir);
        expect(xml, isNot(contains('colorBackground')), reason: dir);
      }
      for (final dir in ['values', 'values-night']) {
        final xml = _read('$_res/$dir/styles.xml');
        expect(
          _item(_style(xml, 'LaunchTheme'), 'android:windowBackground'),
          '@drawable/launch_background',
          reason: dir,
        );
        expect(
          _item(_style(xml, 'NormalTheme'), 'android:windowBackground'),
          '@drawable/splash_window',
          reason: dir,
        );
      }
    });

    test('Android 12+: paper and only the dot, no icon background, no '
        'animation', () {
      for (final dir in ['values-v31', 'values-night-v31']) {
        final launch = _style(_read('$_res/$dir/styles.xml'), 'LaunchTheme');
        expect(
          _item(launch, 'android:windowSplashScreenBackground'),
          '@color/splash_paper',
          reason: dir,
        );
        expect(
          _item(launch, 'android:windowSplashScreenAnimatedIcon'),
          '@drawable/splash_dot',
          reason: dir,
        );
        expect(
          _item(launch, 'android:windowSplashScreenAnimationDuration'),
          '0',
          reason: dir,
        );
        expect(
          _item(launch, 'android:windowSplashScreenIconBackgroundColor'),
          isNull,
          reason: dir,
        );
        expect(
          _item(launch, 'android:windowBackground'),
          '@drawable/launch_background',
          reason: dir,
        );
      }
      expect(
        _read('$_res/values-v31/styles.xml'),
        contains('Theme.Light.NoTitleBar'),
      );
      expect(
        _read('$_res/values-night-v31/styles.xml'),
        contains('Theme.Black.NoTitleBar'),
      );
    });

    test('the window behind Flutter is paper with the same centered dot', () {
      final xml = _read('$_res/drawable/splash_window.xml');
      expect(xml, contains('<item android:drawable="@color/splash_paper" />'));
      expect(xml, contains('android:width="16dp"'));
      expect(xml, contains('android:height="16dp"'));
      expect(xml, contains('android:gravity="center"'));
      expect(xml, contains('<solid android:color="@color/splash_dot" />'));
    });

    test('the dot drawable: 16dp across, centered on the 288dp canvas', () {
      final xml = _read('$_res/drawable/splash_dot.xml');
      expect(xml, contains('android:width="288dp"'));
      expect(xml, contains('android:viewportWidth="288"'));
      expect(xml, contains('android:fillColor="@color/splash_dot"'));
      // A circle of radius 8 from (136, 144) to (152, 144): center 144.
      expect(xml, contains('M136,144a8,8 0,1 0,16 0a8,8 0,1 0,-16 0z'));
    });
  });

  group('iOS (checked by inspection: no macOS runner here)', () {
    Map<String, String> colorset(String name) {
      final json = jsonDecode(
        _read('$_ios/Assets.xcassets/$name.colorset/Contents.json'),
      ) as Map<String, dynamic>;
      String hex(Map<String, dynamic> entry) {
        final c = (entry['color'] as Map)['components'] as Map;
        String part(String key) => (c[key] as String).substring(2);
        return '#${part('red')}${part('green')}${part('blue')}'.toUpperCase();
      }

      final colors = (json['colors'] as List).cast<Map<String, dynamic>>();
      return {
        for (final entry in colors)
          entry.containsKey('appearances') ? 'dark' : 'light': hex(entry),
      };
    }

    test('LaunchPaper and LaunchDot equal AppPalette, light and dark', () {
      expect(colorset('LaunchPaper'), {
        'light': _hex(AppPalette.light.surface),
        'dark': _hex(AppPalette.dark.surface),
      });
      expect(colorset('LaunchDot'), {
        'light': _hex(AppPalette.light.primary),
        'dark': _hex(AppPalette.dark.primary),
      });
    });

    test('the storyboard is paper with a centered 16pt round dot', () {
      final xml = _read('$_ios/Base.lproj/LaunchScreen.storyboard');
      expect(xml, isNot(contains('LaunchImage')));
      expect(
        xml,
        contains('<color key="backgroundColor" name="LaunchPaper"/>'),
      );
      expect(xml, contains('<color key="backgroundColor" name="LaunchDot"/>'));
      expect(xml, contains('firstAttribute="width" constant="16"'));
      expect(xml, contains('firstAttribute="height" constant="16"'));
      expect(xml, contains('keyPath="layer.cornerRadius"'));
      expect(xml, contains('<integer key="value" value="8"/>'));
      // Centered on the view itself (the window), not on the safe area.
      expect(
        xml,
        contains(
          'firstAttribute="centerX" secondItem="Ze5-6b-2t3" '
          'secondAttribute="centerX"',
        ),
      );
      expect(
        xml,
        contains(
          'firstAttribute="centerY" secondItem="Ze5-6b-2t3" '
          'secondAttribute="centerY"',
        ),
      );
      expect(
        Directory('$_ios/Assets.xcassets/LaunchImage.imageset').existsSync(),
        isFalse,
      );
    });
  });
}
