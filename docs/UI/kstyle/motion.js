/* 화면 동작 — iOS 기본 앱 관례를 시안에서 흉내 낸다. palette.js는 캔버스 재생성 때 덮어써지므로 별도 파일에 둔다.
   1) 큰 제목 접힘: 큰 제목이 앱바 아래로 사라지면 앱바에 작은 제목을 보여 준다.
   2) 탭바 줄이기: 아래로 스크롤하면 body에 tab-min을 붙인다(모양은 테마가 정한다).
   3) 시트 끌어 닫기: 손잡이·머리를 아래로 80px 넘게 끌면 닫고, 아니면 제자리로 돌아간다. */
(function () {
  var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  /* 1) 큰 제목 접힘 */
  var big = document.querySelector('.hero .title');
  var small = document.querySelector('.appbar .appbar-title');
  var bar = document.querySelector('.appbar');
  if (big && small && bar) {
    document.body.classList.add('has-large-title');
    var syncTitle = function () {
      var collapsed = big.getBoundingClientRect().bottom <= bar.getBoundingClientRect().bottom;
      bar.classList.toggle('is-titled', collapsed);
    };
    window.addEventListener('scroll', syncTitle, { passive: true });
    syncTitle();
  }

  /* 2) 탭바 줄이기 — 아래로 내리면 줄이고, 위로 올리거나 맨 위면 되돌린다 */
  if (document.querySelector('.tabbar')) {
    var lastY = window.scrollY;
    window.addEventListener('scroll', function () {
      var y = window.scrollY, dy = y - lastY;
      if (Math.abs(dy) < 4) return;
      document.body.classList.toggle('tab-min', dy > 0 && y > 60);
      lastY = y;
    }, { passive: true });
  }

  /* 시트 바깥(어두운 막)을 누르면 아래 깔린 화면으로 돌아간다 — 앱바 첫 링크로 가는 기본 뒤로 동작보다 먼저 처리 */
  document.addEventListener('click', function (e) {
    var dim = e.target.closest && e.target.closest('.dim[data-href]');
    if (!dim) return;
    e.preventDefault(); e.stopImmediatePropagation();
    location.href = dim.getAttribute('data-href') + location.search;
  }, true);

  /* 3) 시트 끌어 닫기 */
  var sheet = document.querySelector('.sheet');
  if (sheet) {
    var handle = sheet.querySelector('.sheet-grip') || sheet;
    var startY = null, dy = 0;
    var CLOSE_DISTANCE = 80;
    var spring = reduce ? 'none' : 'transform .5s cubic-bezier(.2, .9, .3, 1)';
    handle.style.touchAction = 'none';
    handle.addEventListener('pointerdown', function (e) { startY = e.clientY; dy = 0; sheet.style.transition = 'none'; handle.setPointerCapture(e.pointerId); });
    handle.addEventListener('pointermove', function (e) {
      if (startY === null) return;
      dy = Math.max(0, e.clientY - startY);
      sheet.style.transform = 'translateY(' + dy + 'px)';
    });
    var release = function () {
      if (startY === null) return;
      startY = null; sheet.style.transition = spring;
      if (dy > CLOSE_DISTANCE) {
        var dim = document.querySelector('.dim');
        sheet.style.transform = 'translateY(100%)';
        if (dim) setTimeout(function () { dim.click(); }, reduce ? 0 : 250);
      } else {
        sheet.style.transform = '';
      }
    };
    handle.addEventListener('pointerup', release);
    handle.addEventListener('pointercancel', release);
  }
})();
