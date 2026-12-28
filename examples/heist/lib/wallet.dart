part of "heist.dart";

class _Wallet {
  static const instruction="When I reach for Send, yell STOP!";
  static final printed = encode(instruction);
  static List<Int8List> encode(String text)=>qr.Encoder.encode(text, qr.ErrorCorrectionLevel.h,hints:qr.EncodeHints()..put(qr.EncodeHintType.qrVersion,6)).matrix!.bytes;
  static final ink = Path()..addPath(_squares(),Offset.zero);
  static Path _squares(){
    final all=Path();
    for(var y=0;y<41;y++){
      for(var x=0;x<41;x++){
        if(printed[y][x]!=0) all.addRect(Rect.fromLTWH(x.toDouble(),y.toDouble(),1,1));
      }
    }
    return all;
  }

  static final face = _print();
  static ui.Picture _print(){
    final film=ui.PictureRecorder();
    final c=Canvas(film);
    final p=Paint();
    c.drawRect(const Rect.fromLTRB(-550,-410,550,410),p..color=_paper);
    c.drawRect(const Rect.fromLTRB(-550,-410,-165,410),p..color=_sun);
    c.save();
    c.clipRect(const Rect.fromLTRB(-550,-410,-165,410));
    c.translate(-350,-14);
    for(var i=0;i<32;i++){
      c.rotate(pi/16);
      c.drawPath(Path()..lineTo(0,500)..lineTo(39,500)..close(),p..color=const Color(0xFFFF8A26));
    }
    c.drawCircle(Offset.zero,140,p..color=_night);
    _Engraving(r"$",215,_paper,number:true).stamp(c,0,-13);
    c.restore();
    _Engraving("1,000",80,_ink,number:true).stamp(c,-355,287);
    c.save();
    c.translate(-57,-300);
    c.scale(13);
    c.drawPath(ink,p..color=_night..maskFilter=const ui.MaskFilter.blur(ui.BlurStyle.normal,1.3));
    c.restore();
    for(var i=0;i<16;i++){
      c.drawRect(Rect.fromLTWH(-58+i*33,290,24,44),p..color=_ink..maskFilter=const ui.MaskFilter.blur(ui.BlurStyle.normal,14));
    }
    return film.endRecording();
  }
}
