import 'dart:math' as math;
import 'dart:ui';

/// CSS-compatible 4x5 color filter matrices for all 7 official LUTANGAI outfits.
abstract final class LutangaiColorFilters {
  static final ColorFilter _shadowFilter = ColorFilter.matrix(
    _compose(<List<double>>[
      _brightness(0.62),
      _saturate(0.70),
      _contrast(1.15),
    ]),
  );

  static final ColorFilter _neonFilter = ColorFilter.matrix(
    _compose(<List<double>>[
      _saturate(2.0),
      _brightness(1.12),
      _hueRotate(28),
    ]),
  );

  static final ColorFilter _goldFilter = ColorFilter.matrix(
    _compose(<List<double>>[
      _sepia(1.0),
      _saturate(3.2),
      _hueRotate(-12),
      _brightness(1.05),
    ]),
  );

  static final ColorFilter _rubyFilter = ColorFilter.matrix(
    _compose(<List<double>>[
      _hueRotate(-40),
      _saturate(1.8),
      _brightness(0.95),
    ]),
  );

  static final ColorFilter _prismFilter = ColorFilter.matrix(
    _compose(<List<double>>[_hueRotate(180), _saturate(1.4)]),
  );

  static final ColorFilter _championFilter = ColorFilter.matrix(
    _compose(<List<double>>[
      _saturate(0.0),
      _brightness(1.35),
      _contrast(1.2),
    ]),
  );

  static ColorFilter? forOutfitId(String outfitId) {
    switch (outfitId) {
      case 'shadow':
        return _shadowFilter;
      case 'neon':
        return _neonFilter;
      case 'gold':
        return _goldFilter;
      case 'ruby':
        return _rubyFilter;
      case 'prism':
        return _prismFilter;
      case 'champion':
        return _championFilter;
      case 'classic':
      default:
        return null;
    }
  }

  static List<double> _brightness(double b) => <double>[
    b,
    0,
    0,
    0,
    0,
    0,
    b,
    0,
    0,
    0,
    0,
    0,
    b,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];

  static List<double> _contrast(double c) {
    final t = 128.0 * (1.0 - c);
    return <double>[c, 0, 0, 0, t, 0, c, 0, 0, t, 0, 0, c, 0, t, 0, 0, 0, 1, 0];
  }

  static List<double> _saturate(double s) {
    const rw = 0.2126;
    const gw = 0.7152;
    const bw = 0.0722;
    final inv = 1.0 - s;
    final r = rw * inv;
    final g = gw * inv;
    final b = bw * inv;
    return <double>[
      r + s,
      g,
      b,
      0,
      0,
      r,
      g + s,
      b,
      0,
      0,
      r,
      g,
      b + s,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
  }

  static List<double> _sepia(double amt) {
    final inv = 1.0 - amt;
    return <double>[
      0.393 + 0.607 * inv,
      0.769 - 0.769 * inv,
      0.189 - 0.189 * inv,
      0,
      0,
      0.349 - 0.349 * inv,
      0.686 + 0.314 * inv,
      0.168 - 0.168 * inv,
      0,
      0,
      0.272 - 0.272 * inv,
      0.534 - 0.534 * inv,
      0.131 + 0.869 * inv,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
  }

  static List<double> _hueRotate(double degrees) {
    final rad = degrees * math.pi / 180.0;
    final cosA = math.cos(rad);
    final sinA = math.sin(rad);
    return <double>[
      0.213 + cosA * 0.787 - sinA * 0.213,
      0.715 - cosA * 0.715 - sinA * 0.715,
      0.072 - cosA * 0.072 + sinA * 0.928,
      0,
      0,
      0.213 - cosA * 0.213 + sinA * 0.143,
      0.715 + cosA * 0.285 + sinA * 0.140,
      0.072 - cosA * 0.072 - sinA * 0.283,
      0,
      0,
      0.213 - cosA * 0.213 - sinA * 0.787,
      0.715 - cosA * 0.715 + sinA * 0.715,
      0.072 + cosA * 0.928 + sinA * 0.072,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
  }

  static List<double> _compose(List<List<double>> matrices) {
    var acc = <double>[
      1,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
    for (final m in matrices) {
      acc = _multiply(m, acc);
    }
    return acc;
  }

  static List<double> _multiply(List<double> a, List<double> b) {
    final out = List<double>.filled(20, 0);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 5; col++) {
        var sum = col == 4 ? a[row * 5 + 4] : 0.0;
        for (var k = 0; k < 4; k++) {
          sum += a[row * 5 + k] * b[k * 5 + col];
        }
        out[row * 5 + col] = sum;
      }
    }
    return out;
  }
}
