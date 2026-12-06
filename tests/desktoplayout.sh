#!/bin/bash
# Carioca at DESKTOP sizes, which nothing checked before.
#
#   ./tests/desktoplayout.sh [game]
#
# phonelayout.sh covers 393x852 and found real bugs there. The desktop went
# unchecked because a hard 78px cap on the card size made it impossible to get
# anything wrong: every layout fitted, with half the table left empty.
#
#   "the cards are really small … i think we might be able to make them more
#    visible by filling up more of the green space"
#
# Taking the cap off made the desktop a real layout again, and immediately
# surfaced two things the cap had been hiding — the fan's lean was computed for
# a card spun about its CENTRE when the origin is its bottom corner, and the
# height rule asked for one pixel more than fits in a small window.
#
# Same iframe trick as phonelayout.sh: --allow-file-access-from-files, so no
# web server and nothing left listening on a port.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
GAME="${1:-$HERE/../carioca.html}"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[ -f "$GAME" ] || { echo "error: game not found at $GAME" >&2; exit 1; }
cp "$GAME" "$TMP/index.html"

cat > "$TMP/probe.html" <<'HTML'
<!doctype html><meta charset="utf-8"><body style="margin:0">
<div id="box"></div><pre id="results">no result</pre>
<script>
// Her 2880x1864 Retina is 1512x982 in points, so 1512x900 is the real target.
// The rest bracket it: a short window, a smaller laptop, and the narrowest
// desktop worth supporting.
var VIEWS=[[1512,900],[1512,760],[1280,800],[1024,640],[768,500]];
var out=[], vi=0, fr=null;
function ok(n,c,x){ out.push((c?'PASS':'FAIL')+' — '+n+(x?'  ['+x+']':'')); }
function setup(w,hand){
  w.eval('G.turn=0; G.phase="meld"; G.roundOver=false;'
    +'G.players[0].hand=Array.from({length:'+hand+'},function(_,i){'
    +' return {rank:RANKS[i%13],suit:SUITS[i%4],isJoker:false,id:"z"+i};});'
    // every seat down with two melds — the busiest the table ever gets
    +'[1,2,3].forEach(function(s){ G.players[s].down=true;'
    +'  G.players[s].melds=[{type:"trio",cards:[{rank:"9",suit:"♠",isJoker:false,id:s+"a"},'
    +'{rank:"9",suit:"♥",isJoker:false,id:s+"b"},{rank:"9",suit:"♦",isJoker:false,id:s+"c"}]},'
    +'{type:"run",cards:[{rank:"4",suit:"♥",isJoker:false,id:s+"d"},'
    +'{rank:"5",suit:"♥",isJoker:false,id:s+"e"},{rank:"6",suit:"♥",isJoker:false,id:s+"f"},'
    +'{rank:"7",suit:"♥",isJoker:false,id:s+"g"}]}]; });'
    +'G.players[0].down=true;'
    +'G.players[0].melds=[{type:"trio",cards:[{rank:"K",suit:"♠",isJoker:false,id:"m1"},'
    +'{rank:"K",suit:"♥",isJoker:false,id:"m2"},{rank:"K",suit:"♦",isJoker:false,id:"m3"}]}];'
    +'render();');
}
function next(){
  if (vi>=VIEWS.length){ document.getElementById('results').textContent=out.join('\n'); return; }
  var V=VIEWS[vi++], W=V[0], H=V[1];
  if (fr) fr.remove();
  fr=document.createElement('iframe');
  fr.style.cssText='width:'+W+'px;height:'+H+'px;border:0';
  fr.src='index.html';
  document.getElementById('box').appendChild(fr);
  fr.addEventListener('load', function(){
    var w=fr.contentWindow, d=fr.contentDocument;
    try { d.getElementById('start-btn').click(); } catch(e){ ok(W+'x'+H+' deals', false, e.message); next(); return; }
    setTimeout(function(){
      var tag='('+W+'x'+H+') ';
      try {
        w.eval('fitCards()'); setup(w, 13);
        var cs=getComputedStyle(d.documentElement);
        var cw=parseFloat(cs.getPropertyValue('--card-w'));
        var mini=parseFloat(cs.getPropertyValue('--mini-w'));
        var micro=parseFloat(cs.getPropertyValue('--micro-w'));

        // THE REQUEST: a big screen gets big cards. 78 was the old ceiling.
        if (W>=1280) ok(tag+'the cards use the room', cw>100, cw+'px');
        ok(tag+'the other seats scale with them', mini>=40 && mini<=64 &&
           micro>=30 && micro<=46 && mini<cw, 'mini '+mini+' micro '+micro+' of '+cw);

        var bad=[];
        [7,13,18,24].forEach(function(n){
          setup(w, n);
          if (d.documentElement.scrollHeight>H+1) bad.push(n+'c: scrolls down');
          if (d.documentElement.scrollWidth >W+1) bad.push(n+'c: scrolls sideways');
          var hi=-1e9,l=1e9,r=-1e9;
          Array.prototype.forEach.call(d.getElementById('my-hand').children,function(c){
            var b=c.getBoundingClientRect();
            hi=Math.max(hi,b.bottom); l=Math.min(l,b.left); r=Math.max(r,b.right); });
          // The fan leans, and a leaning card is wider than a card.
          if (l<-1||r>W+1) bad.push(n+'c: fan off the side ('+Math.round(l)+'..'+Math.round(r)+')');
          if (hi>H+1) bad.push(n+'c: fan off the bottom by '+Math.round(hi-H));
        });
        ok(tag+'nothing runs off the table, at any hand size',
           bad.length===0, bad.length?bad.join('; '):'7, 13, 18, 24 cards');

        setup(w, 13);
        var rows=['row-north','row-mid','row-melds','row-acts','row-hand'].map(function(id){
          var e=d.getElementById(id); return e?{id:id,r:e.getBoundingClientRect()}:null;}).filter(Boolean);
        var clash=[];
        for (var i=0;i+1<rows.length;i++)
          if (rows[i].r.bottom>rows[i+1].r.top+1) clash.push(rows[i].id+'/'+rows[i+1].id);
        ok(tag+'the rows do not collide', clash.length===0, clash.join(', '));

        var cen=d.getElementById('centre').getBoundingClientRect(), over=[];
        [1,3].forEach(function(s){
          var e=d.getElementById('seat-'+s); if(!e) return;
          var b=e.getBoundingClientRect();
          if (Math.min(cen.right,b.right)-Math.max(cen.left,b.left)>2 &&
              Math.min(cen.bottom,b.bottom)-Math.max(cen.top,b.top)>2) over.push('seat-'+s);
        });
        ok(tag+'the side seats keep off the stock', over.length===0, over.join(', '));
      } catch(e){ ok(tag+'threw', false, e.message); }
      next();
    }, 500);
  });
}
next();
</script>
HTML

out="$("$CHROME" --headless --disable-gpu --allow-file-access-from-files \
      --virtual-time-budget=120000 --dump-dom "$TMP/probe.html" 2>/dev/null \
      | sed -n '/<pre id="results">/,/<\/pre>/p' | sed 's/<[^>]*>//g')"
echo "Desktop layout"
echo "$out"
pass=$(echo "$out" | grep -c '^PASS')
fail=$(echo "$out" | grep -c '^FAIL')
echo "── $pass passing, $fail failing ──"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
