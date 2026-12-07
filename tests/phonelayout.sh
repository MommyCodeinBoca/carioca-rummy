#!/bin/bash
# Carioca at a real phone size.
#
#   ./tests/phonelayout.sh [game] [W] [H]
#
# A file:// iframe is cross-origin and contentDocument comes back null, which
# reads like the game failed to load. --allow-file-access-from-files settles it
# in one flag; the Canasta harness runs a web server for the same reason, which
# works and is three times the moving parts.
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
GAME="${1:-$HERE/../carioca.html}"
W="${2:-393}"; H="${3:-852}"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[ -f "$GAME" ] || { echo "error: game not found at $GAME" >&2; exit 1; }

# Given no size, check BOTH ways up. The phone is held upright nearly always,
# and that is exactly why landscape went unlooked at and was quietly
# overflowing: 268px of the 393 available was fixed furniture, the top row
# alone took 196 of it, and the middle row — West and East — was squeezed to
# nothing.
if [ $# -lt 3 ]; then
  rc=0
  "$0" "$GAME" 393 852 || rc=1
  echo
  "$0" "$GAME" 852 393 || rc=1
  exit $rc
fi

cp "$GAME" "$TMP/index.html"

cat > "$TMP/probe.html" <<'HTML'
<!doctype html><meta charset="utf-8"><body style="margin:0">
<iframe id="f" src="index.html" style="width:__W__px;height:__H__px;border:0"></iframe>
<pre id="results">no result</pre>
<script>
var W = __W__, H = __H__;
document.getElementById('f').addEventListener('load', function(){
  var w = f.contentWindow, d = f.contentDocument;
  var out = [], ok = function(n,c,x){ out.push((c?'PASS':'FAIL')+' — '+n+(x?'  ['+x+']':'')); };
  function finish(){ document.getElementById('results').textContent = out.join('\n'); }
  try {
    d.getElementById('start-btn').click();
  } catch (e) { ok('the game deals', false, e.message); finish(); return; }
  setTimeout(function(){
    try {
      // Pin a human turn: mid-AI-turn the action bar is empty, which is not a
      // fact about the layout. Through eval, since top-level let is not on window.
      var staged = w.eval('try { G.turn = 0; G.phase = "meld"; render(); "ok" }'
                        + ' catch (e) { "ERR " + e.message }');
      ok('a human turn can be pinned', staged === 'ok', staged);
      ok('the iframe really is ' + W + 'px wide', w.innerWidth === W, 'innerWidth ' + w.innerWidth);
      ok('cards were dealt',
         w.eval('G.players[0].hand.length') > 0, w.eval('G.players[0].hand.length') + ' in hand');

      ok('the page does not scroll sideways',
         d.documentElement.scrollWidth <= w.innerWidth,
         d.documentElement.scrollWidth + ' vs ' + w.innerWidth);
      ok('nor up and down',
         d.documentElement.scrollHeight <= w.innerHeight + 1,
         d.documentElement.scrollHeight + ' vs ' + w.innerHeight);

      // The hand must be whole and on the screen.
      var lo = 0, rt = 0, lf = 1e9;
      Array.prototype.forEach.call(d.getElementById('my-hand').children, function(c){
        var r = c.getBoundingClientRect();
        lo = Math.max(lo, r.bottom); rt = Math.max(rt, r.right); lf = Math.min(lf, r.left);
      });
      ok('no card hangs off the bottom', lo <= w.innerHeight + 1, Math.round(lo)+' of '+w.innerHeight);
      ok('nor off either side', rt <= W + 1 && lf >= -1,
         'left '+Math.round(lf)+'  right '+Math.round(rt));

      // A DEALT HAND IS NOT THE BIGGEST HAND. The opening contract deals
      // seven, the last deals thirteen, and stealing grows it further. This
      // only ever looked at whatever happened to be on the table, so it passed
      // for weeks while thirteen cards ran off both edges of the phone — and a
      // card off the edge is a card you cannot see you have selected.
      //
      // Checked in BOTH phases, because the action row is taller in the draw
      // phase — "Draw from stock" and "Take the face-up card" are long enough
      // that the sort buttons wrap to a second line at 393px. A second row of
      // buttons is exactly the thing that would push the fan off the bottom.
      var sizes = [7, 11, 13, 18, 24], bad = [];
      var combos = [];
      sizes.forEach(function(n){
        combos.push([n, 'meld', 'G.turn=0; G.phase="meld";']);
        combos.push([n, 'draw', 'G.turn=0; G.phase="draw"; G.pileDead=false;']);
      });
      combos.forEach(function(cb){
        var n = cb[0];
        w.eval(cb[2]
             + 'G.players[0].hand=Array.from({length:'+n+'},function(_,i){'
             + ' return {rank:RANKS[i%13],suit:SUITS[i%4],isJoker:false,id:"z"+i}; });'
             + 'render();');
        var l2=1e9, r2=-1e9, b2=0;
        Array.prototype.forEach.call(d.getElementById('my-hand').children, function(c){
          var r=c.getBoundingClientRect();
          l2=Math.min(l2,r.left); r2=Math.max(r2,r.right); b2=Math.max(b2,r.bottom);
        });
        if (l2 < -1 || r2 > W + 1 || b2 > w.innerHeight + 1)
          bad.push(n+' cards ('+cb[1]+'): left '+Math.round(l2)+' right '+Math.round(r2)
                   +' bottom '+Math.round(b2)+' of '+w.innerHeight);
      });
      ok('every hand size fits, in both phases', bad.length === 0,
         bad.length ? bad.join('; ') : sizes.join(', ')+' cards x draw/meld');

      // Every control reachable — IN EVERY PHASE.
      //
      // This only ever looked at the meld phase, which is the roomiest one.
      // The draw phase is the crowded one: "Draw from stock" and "Take the
      // face-up card" are long labels, and v1.7 added the two sort buttons to
      // that row. Checking one phase would have missed it entirely.
      var phases = [
        ['draw', 'G.turn=0; G.phase="draw"; G.pileDead=false;'],
        ['meld', 'G.turn=0; G.phase="meld";'],
        ['waiting', 'G.turn=1; G.phase="draw";']
      ];
      var offAll = [], seen = 0;
      phases.forEach(function(ph){
        w.eval(ph[1]
             + 'G.players[0].hand=Array.from({length:11},function(_,i){'
             + ' return {rank:RANKS[i%13],suit:SUITS[i%4],isJoker:false,id:"q"+i}; });'
             + 'render();');
        var btns = [].slice.call(d.querySelectorAll('#actions .action-btn, .round-btn'));
        seen += btns.length;
        btns.forEach(function(b){
          var r = b.getBoundingClientRect();
          if (r.right > W + 1 || r.left < -1 || r.bottom > w.innerHeight + 1)
            offAll.push(ph[0]+': "'+b.textContent.trim()+'" right '+Math.round(r.right));
        });
      });
      ok('every button is on the screen, in every phase', offAll.length === 0,
         offAll.length ? offAll.join('; ') : seen + ' checked across 3 phases');

      // Text in the top strip must not pile up on itself.
      var boxes = [];
      Array.prototype.forEach.call(d.querySelectorAll('*'), function(e){
        if (e.children.length) return;
        if (e.closest('#overlay, #banner, #hold-wrap')) return;
        var t = e.textContent.trim(); if (!t) return;
        var r = e.getBoundingClientRect();
        if (r.width > 0 && r.top < 120) boxes.push({ t: t.slice(0,16), r: r });
      });
      var hits = [];
      for (var i=0;i<boxes.length;i++) for (var j=i+1;j<boxes.length;j++){
        var a=boxes[i].r, b=boxes[j].r;
        if (Math.min(a.right,b.right)-Math.max(a.left,b.left) > 2 &&
            Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top) > 2)
          hits.push('"'+boxes[i].t+'" x "'+boxes[j].t+'"');
      }
      ok('no text in the top strip overlaps', hits.length === 0,
         hits.length ? hits.slice(0,3).join('; ') : boxes.length+' runs checked');

      // Cards big enough to read.
      //
      //   "the cards are larger on my desktop but not on the iphone"
      //
      // The width rule asked for room for thirteen cards at FULL spread, which
      // on a 393px screen is 30px, and the floor then gave 38. The fan
      // overlaps, so what actually has to hold is that the visible sliver of
      // each card still carries its corner index — see fitCards(). 48 is well
      // under what that yields (54 at 393x852) and well over the old 38, so it
      // fails loudly if the rule is ever reverted.
      // On its side there is simply less height to spend — 47 is the measured
      // ceiling at 852x393 against 147 at 393x852 — so the bar is lower there
      // rather than absent.
      var cw = parseFloat(getComputedStyle(d.documentElement).getPropertyValue('--card-w'));
      var want = H > W ? 60 : 36;
      ok('cards are big enough to read', cw >= want, cw + 'px wide, wanted ' + want);

      // EVERY SEAT'S CONTENT, not just its box.
      //
      // The side seats sit in a narrow column and their header — name, count,
      // DOWN, what they just did, score — is wider than it. Centred and
      // unwrapped, it overflowed half off each side, so West's name and its
      // DOWN badge were off the left edge of the phone entirely. The box
      // itself was within bounds the whole time, which is why checking the
      // box found nothing. DOWN is not decoration: it says whether she may
      // lay off onto them.
      var spill = [];
      ['seat-1', 'seat-2', 'seat-3'].forEach(function (id) {
        var e = d.getElementById(id); if (!e) return;
        var lo = 1e9, hi = -1e9;
        e.querySelectorAll('*').forEach(function (x) {
          var b = x.getBoundingClientRect();
          if (b.width < 1 && b.height < 1) return;
          lo = Math.min(lo, b.left); hi = Math.max(hi, b.right);
        });
        if (lo < -1 || hi > W + 1) spill.push(id + ' [' + Math.round(lo) + '..' + Math.round(hi) + ']');
      });
      ok('no seat spills off the side', spill.length === 0,
         spill.length ? spill.join(' ') : 'all three on screen');

      // ...AT EVERY HAND SIZE THEY CAN HOLD.
      //
      // Their backs overlapped by a fixed fraction of a card, so the row grew
      // with the hand and ran off both edges from eleven cards up — and the
      // last contracts deal thirteen. The dealt seven fitted, which is all
      // this ever looked at.
      var wide = [];
      [9, 11, 13].forEach(function (n) {
        w.eval('[1,2,3].forEach(function(s){'
             + ' G.players[s].hand=Array.from({length:' + n + '},function(_,i){'
             + '  return {rank:RANKS[i%13],suit:SUITS[i%4],isJoker:false,id:s+"q"+i};});});'
             + 'render();');
        ['seat-1', 'seat-2', 'seat-3'].forEach(function (id) {
          var e = d.getElementById(id); if (!e) return;
          var lo = 1e9, hi = -1e9;
          e.querySelectorAll('*').forEach(function (x) {
            var b = x.getBoundingClientRect();
            if (b.width < 1 && b.height < 1) return;
            lo = Math.min(lo, b.left); hi = Math.max(hi, b.right);
          });
          if (lo < -1 || hi > W + 1) wide.push(n + 'c ' + id);
        });
      });
      ok('...nor when the others hold a full hand', wide.length === 0,
         wide.length ? wide.join(' ') : '9, 11, 13 cards each');

      // THE NOTCH.
      //
      //   "at the top the contract has disappeared"
      //
      // viewport-fit=cover hands the page the whole screen, the strip behind
      // the clock included, and nothing used the safe-area insets — so in a
      // PWA the contract line was drawn underneath the status bar. The insets
      // come through :root variables so they can be forced here; a headless
      // browser reports them as zero and would otherwise prove nothing.
      d.documentElement.style.setProperty('--safe-top', '59px');
      d.documentElement.style.setProperty('--safe-bottom', '34px');
      w.eval('fitCards(); G.turn=0; G.phase="meld"; render();');
      var under = [];
      ['contract-line', 'btn-menu', 'btn-help', 'btn-settings'].forEach(function (id) {
        var e = d.getElementById(id); if (!e) return;
        if (e.getBoundingClientRect().top < 59) under.push(id);
      });
      ok('nothing hides behind the status bar', under.length === 0,
         under.length ? under.join(', ') + ' under the notch' : 'all four clear of it');
      var fanLow = -1e9;
      Array.prototype.forEach.call(d.getElementById('my-hand').children, function (c) {
        fanLow = Math.max(fanLow, c.getBoundingClientRect().bottom);
      });
      ok('...and the hand clears the home indicator',
         fanLow <= H - 34 + 1, Math.round(fanLow) + ' of ' + (H - 34));
      d.documentElement.style.setProperty('--safe-top', '0px');
      d.documentElement.style.setProperty('--safe-bottom', '0px');
      w.eval('fitCards(); render();');

      // A SHALLOW FAN THAT USES THE WHOLE WIDTH.
      //
      //   "the cards are closer to each other side by side … the cards begin
      //    to collide with one another after a while"
      //
      // Two separate things, and the second one is the subtler:
      //
      //  · TILT. Up to 4.5 degrees a card meant a long hand crossed its own
      //    edges at a dozen angles and read as a wall of pips.
      //  · SPREAD. fitCards() sized the cards from its own private copy of
      //    the lean formula while renderFan() laid them out with another.
      //    Flattening the fan changed one and not the other, so the room the
      //    flatter fan freed was never spent and the cards stayed small. One
      //    formula now — fanLean() — and this catches them drifting apart,
      //    because a fan sized for a bigger lean than it has leaves a visible
      //    margin down both sides.
      var fanBad = [];
      [7, 13, 22].forEach(function (n) {
        w.eval('G.turn=0; G.phase="meld";'
             + 'G.players[0].hand=Array.from({length:' + n + '},function(_,i){'
             + ' return {rank:RANKS[i%13],suit:SUITS[i%4],isJoker:false,id:"y"+i};});'
             + 'render();');
        var kids = [].slice.call(d.getElementById('my-hand').children);
        var lo = 1e9, hi = -1e9, tilt = 0;
        kids.forEach(function (k) {
          var b = k.getBoundingClientRect();
          lo = Math.min(lo, b.left); hi = Math.max(hi, b.right);
          var m = /rotate\(([-0-9.]+)deg\)/.exec(k.style.transform || '');
          if (m) tilt = Math.max(tilt, Math.abs(parseFloat(m[1])));
        });
        if (tilt > 12) fanBad.push(n + 'c tilts ' + tilt.toFixed(1) + '°');
        // Spread is only expected to fill the screen when the WIDTH is what
        // limits the overlap. A short hand on a wide screen spaces its cards
        // at the 0.82-of-a-card cap and is meant to sit narrower than the
        // table — asserting otherwise would be demanding a bug.
        // Measured from the geometry, not from rotated bounding boxes: the
        // end cards lean, so the gap between their boxes is not the overlap.
        var cwNow = parseFloat(getComputedStyle(d.documentElement)
                      .getPropertyValue('--card-w'));
        var natural = cwNow + cwNow * 0.82 * (n - 1);   // the widest it would ever be
        var capped = natural < W * 0.85;
        if (!capped && (hi - lo) / W < 0.85) fanBad.push(n + 'c spans only ' +
            Math.round((hi - lo) / W * 100) + '% of the width');
      });
      ok('the fan is shallow and uses the width', fanBad.length === 0,
         fanBad.length ? fanBad.join('; ') : '7, 13, 22 cards');
    } catch (e) { ok('the probe ran', false, e.message); }
    finish();
  }, 700);
});
</script></body>
HTML
sed -i '' "s/__W__/$W/g; s/__H__/$H/g" "$TMP/probe.html"

out=$("$CHROME" --headless=new --disable-gpu --force-device-scale-factor=1 \
      --allow-file-access-from-files \
      --window-size=$((W+40)),$((H+260)) --virtual-time-budget=20000 \
      --dump-dom "file://$TMP/probe.html" 2>/dev/null \
      | sed -n '/<pre id="results">/,/<\/pre>/p' | sed 's/<[^>]*>//g' \
      | perl -pe 's/(PASS — |FAIL — )/\n$1/g')

echo "Phone layout: ${W}x${H}"
if [ -z "$out" ] || ! grep -q 'PASS\|FAIL' <<<"$out"; then
  echo "FAIL — probe produced no output"; exit 1
fi
echo "$out" | grep -E '^(PASS|FAIL)'
p=$(grep -c '^PASS' <<<"$out"); f=$(grep -c '^FAIL' <<<"$out")
echo "── $p passing, $f failing ──"
exit $((f > 0))
