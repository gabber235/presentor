part of "heist.dart";

class _Vault {
  _Vault(this.c,this.s,this.dark);
  final Canvas c;
  final double s;
  final bool dark;
  final p = Paint();

  late final slide=Curves.easeInCubic.transform(((s-1.0)/1.52).clamp(0,1));
  late final pull=Curves.easeInOutCubic.transform(((s-2.6)/2.75).clamp(0,1));
  late final swing=Curves.easeInOutSine.transform(((s-3.98)/2.25).clamp(0,1));
  late final angle=.53-.29*slide + 2.98*swing-.17*Curves.easeOut.transform(((s-6.2)/.8).clamp(0,1));
  late final steel=1-Curves.easeInOut.transform(((angle-.64)/.91).clamp(0,1));
  late final zoom=1.36-.4*pull-.09*swing;
  late final Matrix4 camera = Matrix4.identity()
    ..translateByDouble(1870-861*slide-60*pull,518+39*pull,0,1)
    ..rotateZ(-.13+.066*slide+.17*sin(pi*swing)-.004*swing)
    ..scaleByDouble(zoom,zoom,1,1)
    ..multiply(Matrix4.identity()..setEntry(3,2,-1/2230))
    ..rotateX(-.14+.24*pull-.13*swing)
    ..rotateY(angle);
  void paint(){
    final lamp=Offset(455+220*swing,228+184*swing);
    c.drawPaint(Paint()..shader=ui.Gradient.radial(lamp,1470,dark?[const Color(0xFF355DAB), const Color(0xFF262660),_night,const Color(0xFF04051D)]:[const Color(0xFFFFF1CF),const Color(0xFFC9D8FA),const Color(0xFF91A9DD),const Color(0xFF455CAD)],[0,.32,.72,1]));
    c.save();
    c.translate(-180*swing,0);
    c.skew(-.74,0);
    for(final x in [490.0,600.0,1180.0,2040.0]){
      c.drawRect(Rect.fromLTWH(x,-20,x==600?505:60,1140),p..color=Color.fromRGBO(136,210,255,dark ? .065:.21));
    }
    c.restore();
    c.drawOval(Rect.fromCenter(center:Offset(992,1090),width:1180-680*sin(swing*pi),height:130),Paint()..color=_night.withValues(alpha:.5)..maskFilter=const ui.MaskFilter.blur(ui.BlurStyle.normal,46));
    if(pull<1) {
      c.save();
      c.translate(-1350*pull,0);
      cash();
      c.restore();
    }
    if(angle<pi/2){
      plate();
    }else{
      paper();
    }
  }

  void cash(){
    c.save();
    c.transform((Matrix4.identity()..translateByDouble(535,493,0,1)..rotateZ(-.135)..multiply(Matrix4.identity()..setEntry(3,2,-1/1800))..rotateY(-.22)..rotateX(.23)).storage);
    for(var i=3;i>=0;i--){
      c.save();
      c.translate(5.0*i,-9.0*i+479);
      c.rotate(.03*i);
      c.drawRect(const Rect.fromLTWH(-730,-790,1540,730),p..color=const Color(0xFF502530));
      c.drawRect(const Rect.fromLTWH(-730,-818,1540,730),p..color=const Color(0xFFFF9128));
      c.restore();
    }
    c.drawRect(const Rect.fromLTWH(-720,-370,1580,735),Paint()..shader=ui.Gradient.linear(const Offset(-670,-420),const Offset(590,180),[_paper,_sun,const Color(0xFFFF8D28)],[0,.54,1]));
    for(var i=0;i<4;i++){
      c.drawRect(Rect.fromLTWH(-675.0+9*i,-325.0+9*i,1410.0-18*i,646.0-18*i),Paint()..style=PaintingStyle.stroke..color=_ink..strokeWidth=i==0?6:1.6);
    }
    c.save();
    c.clipRect(const Rect.fromLTWH(-636,-286,1350,570));
    for(var i=0;i<60;i++){
      c.rotate(pi/30);
      c.drawPath(Path()..lineTo(0,900)..lineTo(36,900)..close(),p..color=const Color(0x38FFF8BD));
    }
    c.restore();
    for(final y in [-235.0,235.0]){
      for(var i=-5;i<6;i++){
        c.save();
        c.translate(i*53,y);
        c.rotate(pi/4);
        c.drawRect(const Rect.fromLTRB(-11,-11,11,11),p..color=_ink);
        c.restore();
      }
    }
    _Engraving(r"$1,000",261,_ink,number:true,weight:800,spacing:-13).stamp(c,-24,-10);
    c.restore();
    c.drawPaint(Paint()..shader=ui.Gradient.linear(const Offset(0,80),const Offset(0,1010),[_night,const Color(0x00080E26),const Color(0x00080E26),_night],[0,.26,.7,1]));
    final x=1220-820*slide;
    c.drawPaint(Paint()..shader=ui.Gradient.linear(Offset(x-250,0),Offset(x+160,100),[const Color(0x0010022D),_night]));
  }

  void plate(){
    final edge=Rect.fromLTRB(-550,-410,550,410);
    final face=RRect.fromRectAndRadius(edge,const Radius.circular(44));
    for(var i=25;i>=0;i--){
      c.save();
      c.transform((camera.clone()..translateByDouble(0,0,-6*i*steel,1)).storage);
      c.drawRRect(face,Paint()..shader=ui.Gradient.linear(const Offset(0,-410),const Offset(0,410),i==25||i==2?[_mint,_blue]:[const Color(0xFF7998FE),const Color(0xFF233FBD),const Color(0xFF11184E),const Color(0xFF22207D)],[if(i!=25&&i!=2)...[0,.12,.87,1]else ...[0,1]]));
      c.restore();
    }
    c.save();
    c.transform(camera.storage);
    c.drawRRect(face,p..color=const Color(0xFF80ABFF));
    c.drawRRect(face.deflate(5),Paint()..shader=ui.Gradient.linear(const Offset(-410,-376),const Offset(440,359),[const Color(0xFF558BFF),_blue,const Color(0xFF262ACA),const Color(0xFF181050)],[0,.35,.72,1]));
    c.drawRRect(face.deflate(27),Paint()..style=PaintingStyle.stroke..strokeWidth=5..color=const Color(0xFF1E2B9D));
    c.drawRRect(face.deflate(30),Paint()..style=PaintingStyle.stroke..strokeWidth=2..color=const Color(0xFF7089FD));
    c.save();
    c.clipRRect(face.deflate(33));
    for(var x= -5;x<=5;x++){
      for(var y= -4;y<=4;y++){
        final tile=Rect.fromCenter(center:Offset(96.0*x,96.0*y),width:93,height:93);
        c.drawRRect(RRect.fromRectAndRadius(tile,const Radius.circular(8)),p..color=(x+y).isEven?const Color(0x120A0766):const Color(0x101356EF));
        if((x.abs()+y.abs())%3==1){
          c.drawArc(tile,.5*pi,.5*pi,true,p..color=const Color(0x16B0DFFF));
        }
      }
    }
    c.skew(-.6,0);
    c.drawRect(Rect.fromLTWH(-575+550*swing,-440,190,900),p..color=const Color(0x19D1EEFF));
    c.drawRect(Rect.fromLTWH(-368+550*swing,-440,20,900),p..color=const Color(0x1AC6F5FF));
    c.restore();
    for(final x in [-476.0,476.0]){
      for(final y in [-335.0,335.0]){
        c.drawCircle(Offset(x,y+5),19,p..color=_ink);
        c.drawCircle(Offset(x,y),17,p..color=const Color(0xFF86B8FF));
        c.drawLine(Offset(x-8,y+5),Offset(x+8,y-5),p..strokeWidth=4..color=_ink);
      }
    }
    c.drawCircle(Offset(38*steel,49*steel),321,Paint()..color=const Color(0x950A043E)..maskFilter=const ui.MaskFilter.blur(ui.BlurStyle.normal,13));
    c.restore();
    for(var i=0;i<3;i++){
      final bolt=Curves.easeInQuad.transform(((s-2.54-.225*i)/.2).clamp(0,1));
      final x=-432-84*bolt;
      final y=-201+201.0*i;
      for(var j=0;j<5;j++){
        c.save();
        c.transform((camera.clone()..translateByDouble(x,y,(12*j+3)*steel,1)).storage);
        final body=RRect.fromRectAndRadius(const Rect.fromLTWH(-108,-56,179,112),const Radius.circular(14));
        c.drawRRect(body,Paint()..shader=ui.Gradient.linear(const Offset(0,-56),const Offset(0,56),j==4?[const Color(0xFFFFE08D),_sun,const Color(0xFFFF842F)]:[const Color(0xFFDA5523),const Color(0xFF58174A),_night],[0,.53,1]));
        if(j==4){
          c.drawRRect(body.deflate(5),Paint()..style=PaintingStyle.stroke..strokeWidth=2..color=_paper);
          c.drawPath(Path()..moveTo(-42,0)..lineTo(-18,-23)..lineTo(5,0)..lineTo(-18,23)..close(),p..color=_ink);
        }
        c.restore();
      }
    }
    dial();
  }

  void dial(){
    final turn=Curves.easeInOutCubic.transform(((s-2.0)/1.36).clamp(0,1))*2.34;
    final spin=turn-.64;
    final metal=Paint()..shader=ui.Gradient.linear(const Offset(-236,-262),const Offset(197,300),[const Color(0xFF486BE7),const Color(0xFF95E5FF),_white,const Color(0xFF7491F7),const Color(0xFF3648CF),const Color(0xFF81A5F1),const Color(0xFF20217B)],[0,.16,.23,.47,.7,.85,1]);
    for(var i=0;i<=7;i++){
      c.save();
      c.transform((camera.clone()..translateByDouble(0,0,i*6*steel,1)).storage);
      c.drawCircle(Offset.zero,318,i==7?metal:(p..color=_night));
      if(i==7){
        c.drawCircle(Offset.zero,300,p..color=_ink);
        c.drawCircle(Offset.zero,224,metal);
        c.drawCircle(Offset.zero,220,p..color=_night);
        c.save();
        c.rotate(spin);
        for(var i=0;i<80;i++){
          final major=i%5==0;
          c.drawLine(Offset(0,major?233:257),const Offset(0,284),p..strokeWidth=major?8:3..color=major?_paper:const Color(0xFF8F9CD9));
          c.rotate(pi/40);
        }
        c.restore();
        c.drawPath(Path()..moveTo(-24,-333)..lineTo(24,-333)..lineTo(0,-285)..close(),p..color=_red);
        c.drawCircle(Offset(38*steel,49*steel),205,Paint()..color=const Color(0xC2060631)..maskFilter=const ui.MaskFilter.blur(ui.BlurStyle.normal,13));
      }
      c.restore();
    }
    for(var i=0;i<=12;i++){
      c.save();
      c.transform((camera.clone()..translateByDouble(0,0,(42+8*i)*steel,1)).storage);
      c.drawCircle(Offset.zero,188,i==12?metal:(p..color=(i==8||i==10)?const Color(0xFF737EE5):const Color(0xFF161C64)));
      if(i==12){
        c.drawCircle(Offset.zero,170,Paint()..shader=ui.Gradient.linear(const Offset(-163,-185),const Offset(165,180),[_mint,_blue,const Color(0xFF231475)],[0,.43,1]));
        c.drawCircle(Offset.zero,148,p..color=_ink);
        c.save();
        c.rotate(spin);
        for(var j=0;j<3;j++){
          c.drawArc(const Rect.fromLTRB(-142,-142,142,142),.06,2*pi/3-.12,true,p..color=[_grape,_mint,_blue][j]);
          c.rotate(2*pi/3);
        }
        c.restore();
      }
      c.restore();
    }
    for(var i=0;i<10;i++){
      c.save();
      c.transform((camera.clone()..translateByDouble(0,0,(138+6*i)*steel,1)..rotateZ(spin)).storage);
      final grip=RRect.fromRectAndRadius(const Rect.fromLTRB(-44,-185,44,185),const Radius.circular(31));
      c.drawRRect(grip,i<9?(p..color=const Color(0xFF761952)):(Paint()..shader=ui.Gradient.linear(const Offset(-44,0),const Offset(44,0),[_paper,_sun,_red],[0,.12,1])));
      if(i==9){
        c.drawCircle(Offset.zero,26,p..color=_night);
        c.drawCircle(Offset.zero,20,p..color=_paper);
        c.drawRect(const Rect.fromLTRB(-11,-4,11,4),p..color=_night);
      }
      c.restore();
    }
  }

  void paper(){
    final elapsed=max(0.0,s-4.9);
    final amplitude=114*sin(5.8*elapsed)*exp(-1.06*elapsed);
    const count=22;
    final base=camera.clone()..rotateY(-pi);
    for(var i=0;i<count;i++){
      final x=-550+50.0*i;
      double curl(double u)=>amplitude*sin(3.9*(u/1100)-3.4*elapsed)+24*(1-swing)*cos(8*u/1100);
      final rise=curl(x);
      final pitch=(curl(x+50)-rise)/50;
      final patch=base.clone()..translateByDouble(x,0,rise,1);
      final tangent=Matrix4.identity()..setEntry(2,0,pitch);
      patch.multiply(tangent);
      c.save();
      c.transform(patch.storage);
      c.clipRect(const Rect.fromLTRB(-.3,-410,50.35,410),doAntiAlias:false);
      c.translate(-x,0);
      c.drawPicture(_Wallet.face);
      c.drawRect(Rect.fromLTWH(x-1,-410,52,820),p..color=_night.withValues(alpha:(.61*(1-swing)+.47*pitch).clamp(0,.82)));
      c.restore();
    }
  }
}
