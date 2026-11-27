/* 스크롤 표시기 — 스크롤하는 동안만 보이고, 멈춘 뒤 1.2초 지나 숨긴다(iOS 스크롤 표시기와 같은 동작).
   모양은 components.css가 정하고, 이 파일은 보일 때의 색만 넣는다.
   Chromium은 클래스만 바꾸면 스크롤 막대를 다시 그리지 않아, 스타일 요소의 내용을 바꿔 다시 그리게 한다.
   palette.js는 캔버스를 다시 만들 때 원본으로 덮어써지므로 이 동작은 별도 파일에 둔다. */
(function () {
  var style = document.createElement('style'), timer;
  document.head.appendChild(style);
  /* 시스템 설정이 아니라 실제 화면 바탕의 밝기로 표시기 색을 고른다(바탕과 대비가 나야 보인다) */
  function isDarkPage() {
    var m = getComputedStyle(document.body).backgroundColor.match(/\d+(\.\d+)?/g);
    if (!m) return false;
    return (0.299 * m[0] + 0.587 * m[1] + 0.114 * m[2]) < 128;
  }
  document.addEventListener('scroll', function () {
    var color = isDarkPage() ? 'rgba(255, 255, 255, .5)' : 'rgba(0, 0, 0, .35)';
    style.textContent = '::-webkit-scrollbar-thumb { background-color: ' + color + '; }';
    clearTimeout(timer);
    timer = setTimeout(function () { style.textContent = ''; }, 1200);
  }, true);
})();
