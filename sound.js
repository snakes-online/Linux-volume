// 桌面声音：容器里是 pulse 空设备 -> ffmpeg -> mp3，经 nginx 的 /stream 实时推过来
// 浏览器不允许网页自动出声，所以先静音把流拉起来，用户点一下按钮只是取消静音
(function () {
  var retry = 0;
  var a = document.createElement('audio');
  a.id = 'hl-audio';
  a.autoplay = true;
  a.muted = true;
  a.preload = 'auto';
  a.volume = 0.9;
  a.style.display = 'none';

  var b = document.createElement('button');
  b.id = 'hl-sound-btn';
  b.textContent = '🔊 声音';
  b.style.cssText = 'position:fixed;right:14px;bottom:14px;z-index:2147483647;padding:7px 14px;' +
    'border:0;border-radius:8px;background:rgba(18,34,48,.82);color:#cfeaff;' +
    'font:13px -apple-system,sans-serif;cursor:pointer;letter-spacing:.5px';

  function label() {
    if (a.muted) {
      b.textContent = retry > 0 ? '🔊 连接中…' : '🔊 声音';
    } else {
      b.textContent = '🔇 静音';
    }
  }

  function start() {
    retry = 0;
    a.src = '/stream?t=' + Date.now();
    var p = a.play();
    if (p && p.catch) p.catch(function () { label(); });
  }

  b.onclick = function () {
    a.muted = !a.muted;
    if (!a.muted) {
      if (a.paused || !a.src) start();
      var p = a.play();
      if (p && p.catch) p.catch(function () { b.textContent = '声音失败'; });
    }
    label();
  };

  a.addEventListener('error', function () {
    // ffmpeg 一次只服务一个连接，断了就自动重连
    if (retry >= 10) { b.textContent = '声音失败'; return; }
    retry++;
    label();
    setTimeout(function () {
      var keepMuted = a.muted;
      a.src = '/stream?t=' + Date.now();
      if (!keepMuted) { a.play().catch(function () {}); }
      else { a.play().catch(function () {}); }
    }, 2000);
  });

  a.addEventListener('playing', function () { label(); });

  function mount() {
    if (!document.body) return setTimeout(mount, 300);
    document.body.appendChild(a);
    document.body.appendChild(b);
    var p = a.play();
    if (p && p.catch) p.catch(function () { label(); });
  }
  mount();
})();
