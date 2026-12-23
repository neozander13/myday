import 'package:material_ui/material_ui.dart';

class Landscape extends CustomPainter {
  const Landscape();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 360, size.height / 700);
    const bounds = Rect.fromLTWH(0, 0, 360, 700);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xff33558e),
            Color(0xffeaa19c),
            Color(0xffffce97),
            Color(0xff344b81),
          ],
          stops: [0, .38, .58, 1],
        ).createShader(bounds),
    );
    final ratio = (size.width / 360) / (size.height / 700);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(284, 144),
        width: 88 / ratio,
        height: 88,
      ),
      Paint()..color = const Color(0xffffe5ba),
    );
    void layer(int rgb, Path path) {
      canvas.drawPath(
        path
          ..lineTo(360, 700)
          ..lineTo(0, 700)
          ..close(),
        Paint()..color = Color(0xff000000 | rgb),
      );
    }

    layer(
      0x9c849e,
      Path()
        ..moveTo(0, 230)
        ..lineTo(83, 168)
        ..lineTo(117, 189)
        ..lineTo(158, 176)
        ..lineTo(215, 210)
        ..lineTo(325, 155)
        ..lineTo(360, 175),
    );
    layer(
      0x686994,
      Path()
        ..moveTo(0, 205)
        ..lineTo(75, 230)
        ..lineTo(130, 282)
        ..lineTo(210, 274)
        ..lineTo(360, 209),
    );
    layer(
      0x425781,
      Path()
        ..moveTo(0, 310)
        ..lineTo(84, 299)
        ..lineTo(173, 330)
        ..lineTo(360, 268),
    );
    layer(
      0x8995b6,
      Path()
        ..moveTo(0, 355)
        ..lineTo(360, 355),
    );
    layer(
      0x53688f,
      Path()
        ..moveTo(0, 364)
        ..lineTo(360, 360)
        ..lineTo(360, 395)
        ..lineTo(83, 475)
        ..lineTo(0, 440),
    );
    layer(
      0x2f466e,
      Path()
        ..moveTo(0, 383)
        ..quadraticBezierTo(100, 421, 169, 494)
        ..lineTo(360, 513),
    );
    layer(
      0x20375a,
      Path()
        ..moveTo(0, 599)
        ..quadraticBezierTo(180, 550, 360, 421),
    );
    layer(
      0x142b4c,
      Path()
        ..moveTo(0, 526)
        ..quadraticBezierTo(140, 627, 360, 601),
    );
  }

  @override
  bool shouldRepaint(Landscape oldDelegate) => false;
}
