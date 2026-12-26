import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/card.dart';
import '../core/model.dart' hide Step;
import 'theme.dart';

/// Ground, then three colours for the tiles. The first tile colour is close to the ground, the last one stands out.
const palettes = [
  ('Vermilion', [Color(0xffe2432c), Color(0xfff28b74), Color(0xff3b0f0a), Color(0xffffe1d2)]),
  ('Cobalt', [Color(0xff2447d8), Color(0xff6d8bff), Color(0xff0c1a55), Color(0xffffd84a)]),
  ('Forest', [Color(0xff0d6a4e), Color(0xff4aa883), Color(0xff04301f), Color(0xfff6b840)]),
  ('Aubergine', [Color(0xff5b2a70), Color(0xff9c67b5), Color(0xff260d33), Color(0xffff8562)]),
  ('Saffron', [Color(0xffeda01c), Color(0xffffd074), Color(0xff5a2c05), Color(0xffd63c26)]),
  ('Teal', [Color(0xff0b7787), Color(0xff55b3bd), Color(0xff04323b), Color(0xffffa877)]),
  ('Graphite', [Color(0xff2c3138), Color(0xff666f7c), Color(0xff101215), Color(0xffe4ec62)]),
  ('Rose', [Color(0xffd43868), Color(0xfff58bab), Color(0xff4a0b23), Color(0xff4c68ff)]),
];

int _hash(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h;
}

/// Small and the same on every phone, unlike [math.Random].
class _Dice {
  _Dice(this._s);
  int _s;
  int roll(int n) {
    _s = (_s * 1664525 + 1013904223) & 0xffffffff;
    return (_s >> 16) % n;
  }
}

enum TileShape { empty, full, quarter, half, dot, leaf, triangle }

class Tile {
  const Tile(this.x, this.y, this.shape, this.turn, this.colour);
  final int x, y, turn, colour;
  final TileShape shape;
}

/// A picture laid from tiles that belongs to one card: the same serial number always lays the same one.
class Mosaic {
  Mosaic(String key, {int? palette, int shuffle = 0}) : colours = palettes[(palette ?? _hash(key)) % palettes.length].$2, tiles = _lay(_hash('$key/$shuffle'));

  factory Mosaic.of(SavedCard c) => Mosaic(c.key, palette: c.palette, shuffle: c.shuffle);

  final List<Color> colours;
  final List<Tile> tiles;
  static const columns = 8;
  static const rows = 5;

  static final _kept = <int, List<Tile>>{};

  static List<Tile> _lay(int seed) => _kept.putIfAbsent(seed, () {
    final d = _Dice(seed);
    // Few shapes at a time make a pattern. All of them make noise.
    final main = [TileShape.quarter, TileShape.half, TileShape.leaf, TileShape.triangle][d.roll(4)];
    final other = [TileShape.dot, TileShape.full, TileShape.quarter, TileShape.half][d.roll(4)];
    final (stepX, stepY) = (d.roll(4), d.roll(4));
    final out = <Tile>[];
    for (var y = 0; y < rows; y++) {
      for (var x = 2; x < columns; x++) {
        // Dense at the right, thinning out towards the name. The two rows under the name stay free for longer.
        final free = y >= 3 ? 5 : 3;
        if (x < free + d.roll(2) || (x < 6 && d.roll(6) == 0)) continue;
        final shape = d.roll(10) < 7 ? main : other;
        out.add(Tile(x, y, shape, (x * stepX + y * stepY + (d.roll(5) == 0 ? 1 : 0)) % 4, const [1, 1, 2, 2, 1, 3][d.roll(6)]));
      }
    }
    return out;
  });
}

void _paintTile(Canvas c, Tile t, double s, Color colour, double grown) {
  if (grown <= 0) return;
  final p = Paint()
    ..color = colour
    ..isAntiAlias = true;
  c.save();
  c.translate((t.x + .5) * s, (t.y + .5) * s);
  c.rotate((t.turn - (1 - grown)) * math.pi / 2);
  c.scale(grown);
  final h = s / 2 + (grown == 1 ? .25 : 0);
  switch (t.shape) {
    case TileShape.empty:
      break;
    case TileShape.full:
      c.drawRect(Rect.fromLTRB(-h, -h, h, h), p);
    case TileShape.dot:
      c.drawCircle(Offset.zero, s * .32, p);
    case TileShape.quarter:
      c.drawPath(
        Path()
          ..moveTo(-h, -h)
          ..lineTo(h, -h)
          ..arcToPoint(Offset(-h, h), radius: Radius.circular(h * 2))
          ..close(),
        p,
      );
    case TileShape.half:
      c.drawPath(
        Path()
          ..moveTo(-h, -h)
          ..arcToPoint(Offset(-h, h), radius: Radius.circular(h))
          ..close(),
        p,
      );
    case TileShape.leaf:
      c.drawPath(
        Path()
          ..moveTo(-h, -h)
          ..arcToPoint(Offset(h, h), radius: Radius.circular(h * 2))
          ..arcToPoint(Offset(-h, -h), radius: Radius.circular(h * 2))
          ..close(),
        p,
      );
    case TileShape.triangle:
      c.drawPath(
        Path()
          ..moveTo(-h, -h)
          ..lineTo(h, -h)
          ..lineTo(-h, h)
          ..close(),
        p,
      );
  }
  c.restore();
}

class _MosaicPainter extends CustomPainter {
  _MosaicPainter(this.mosaic, this.laid) : super(repaint: laid);
  final Mosaic mosaic;
  final Animation<double> laid;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = mosaic.colours[0]);
    final s = size.width / Mosaic.columns;
    canvas.translate(0, (size.height - s * Mosaic.rows) / 2);
    final t = laid.value;
    for (final tile in mosaic.tiles) {
      // From the lower right, where a hand would hold the card, to the upper left.
      final wait = ((Mosaic.columns - 1 - tile.x) + (Mosaic.rows - 1 - tile.y)) / (Mosaic.columns + Mosaic.rows) * .6;
      final own = ((t - wait) / .4).clamp(0.0, 1.0);
      _paintTile(canvas, tile, s, mosaic.colours[tile.colour], t >= 1 ? 1 : lively.transform(own).clamp(0.0, 1.2));
    }
  }

  @override
  bool shouldRepaint(_MosaicPainter o) => o.mosaic.tiles != mosaic.tiles || o.mosaic.colours != mosaic.colours || o.laid != laid;
}

/// The face of a card. Its text grows with the card and not with the system's text size, because it is a picture of a
/// card; everything on it is also said in plain text on the page behind it.
class CardFace extends StatelessWidget {
  const CardFace({
    super.key,
    required this.mosaic,
    required this.name,
    required this.detail,
    this.trailing,
    this.laid = const AlwaysStoppedAnimation(1),
    this.job = false,
    this.pinned = false,
  });

  CardFace.saved(SavedCard c, {super.key, this.laid = const AlwaysStoppedAnimation(1)})
    : mosaic = Mosaic.of(c),
      name = c.name,
      detail = c.name == c.read.subtitle ? c.read.chip : c.read.subtitle,
      trailing = c.read.purse?.balance?.toString(),
      job = c.job.isNotEmpty,
      pinned = c.pinned;

  CardFace.fresh(CardRead r, {super.key, this.laid = const AlwaysStoppedAnimation(1)})
    : mosaic = Mosaic(r.key),
      name = r.title,
      detail = r.subtitle,
      trailing = r.purse?.balance?.toString(),
      job = false,
      pinned = false;

  final Mosaic mosaic;
  final String name, detail;
  final String? trailing;
  final Animation<double> laid;
  final bool job, pinned;

  @override
  Widget build(BuildContext context) {
    final ground = mosaic.colours[0];
    final on = ground.computeLuminance() > .36 ? const Color(0xff1c1206) : Colors.white;
    return Semantics(
      label: '$name, $detail${trailing == null ? '' : ', $trailing'}',
      excludeSemantics: true,
      child: AspectRatio(
        aspectRatio: 1.586,
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            TextStyle style(double size, double weight, [String family = 'Hanken']) => TextStyle(
              fontFamily: family,
              fontSize: w * size,
              height: 1.12,
              color: on,
              decoration: TextDecoration.none,
              fontVariations: [FontVariation.weight(weight)],
              fontWeight: FontWeight.w600,
              letterSpacing: family == 'Bricolage' ? -w * size * .02 : 0,
            );
            return ClipRRect(
              borderRadius: BorderRadius.circular(w * .055),
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _MosaicPainter(mosaic, laid),
                  child: Padding(
                    padding: EdgeInsets.all(w * .06),
                    child: MediaQuery.withNoTextScaling(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (job) Icon(Icons.bolt_rounded, color: on, size: w * .07),
                              if (pinned) Icon(Icons.push_pin_rounded, color: on, size: w * .055),
                            ],
                          ),
                          const Spacer(),
                          if (trailing != null) Text(trailing!, style: style(.05, 600)),
                          SizedBox(height: w * .01),
                          // One line, because in the wallet only this edge of the card is seen. A long name gets smaller, a very long one ends.
                          SizedBox(
                            width: w * .62,
                            height: w * .095, //
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.bottomLeft,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: w * 1.05),
                                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style(.082, 700, 'Bricolage')),
                              ),
                            ),
                          ),
                          SizedBox(height: w * .012),
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: w * .56),
                            child: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: style(.04, 500)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// What the start page shows while it waits: a floor of dots that a wave runs through, from where the card should go.
/// [near] is 0 while nothing is there and rises to 1 when a card is being read.
class Waiting extends StatefulWidget {
  const Waiting({super.key, required this.near, this.asleep = false});
  final Animation<double> near;
  final bool asleep;

  @override
  State<Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<Waiting> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, duration: const Duration(seconds: 60));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(Waiting old) {
    super.didUpdateWidget(old);
    _run();
  }

  void _run() {
    final rest = still(context) || widget.asleep;
    if (rest) {
      _time.stop();
      _time.value = .0113;
    } else if (!_time.isAnimating) {
      _time.repeat();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tones.of(context);
    return RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _WavePainter(_time, widget.near, ink, widget.asleep)),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.time, this.near, this.ink, this.asleep) : super(repaint: Listenable.merge([time, near]));
  final Animation<double> time;
  final Animation<double> near;
  final Tones ink;
  final bool asleep;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 25.0;
    final centre = size.center(Offset.zero);
    final seconds = time.value * 60;
    final n = near.value;
    final reach = size.shortestSide * .56;
    final paint = Paint()..isAntiAlias = true;
    final quiet = ink.soft.withValues(alpha: .22);
    final across = (size.width / 2 / gap).floor();
    final down = (size.height / 2 / gap).floor();
    for (var j = -down; j <= down; j++) {
      for (var i = -across; i <= across; i++) {
        final d = math.sqrt((i * i + j * j).toDouble()) * gap;
        if (d > reach) continue;
        final edge = 1 - math.pow(d / reach, 3);
        final wave = asleep ? 0.0 : math.pow(.5 + .5 * math.cos(d / 34 - seconds * (2.6 + n * 5)), 3).toDouble();
        final strong = (wave * (1 - n) + n) * edge;
        final at = centre + Offset(i * gap, j * gap);
        final half = (2.1 + strong * 8.4) * (.5 + .5 * edge);
        paint.color = Color.lerp(quiet, ink.accent, strong)!.withValues(alpha: (quiet.a + strong * .85) * edge);
        // A dot that swells into a tile.
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCircle(center: at, radius: half), Radius.circular(half * (1 - .72 * strong))), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_WavePainter o) => o.ink != ink || o.asleep != asleep;
}
