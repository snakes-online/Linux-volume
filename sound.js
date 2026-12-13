// 给 noVNC 页面加一个"声音"按钮：拉 /stream（容器里 pulse 空设备 → ffmpeg → mp3 实时流）
// 浏览器只允许"静音自动播放"，所以先静音把流跑起来，用户点一下按钮只是取消静音
(function () {
  var a = document.createElement('audio');
  a.id = 'hl-audio';
  a.autoplay = true;
  a.muted = true;
  a.preload = 'auto';
  a.volume = 0.9;
  a.src = '/stream';
  a.style.display = 'none';

  var b = document.createElement('button');
  b.textContent = '🔊 声音';
  b.style.cssText = 'position:fixed;right:14px;bottom:14px;z-index:99999;padding:7px 14px;' +
    'border:0;border-radius:8px;background:rgba(18,34,48,.82);color:#cfeaff;' +
    'font:13px -apple-system,sans-serif;cursor:pointer;letter-spacing:.5px';

  b.onclick = function () {
    a.muted = !a.muted;
    if (!a.muted && a.paused) {
      var p = a.play();
      if (p && p.catch) p.catch(function () { b.textContent = '声音失败'; });
    }
    b.textContent = a.muted ? '🔊 声音' : '🔇 静音';
  };

  a.addEventListener('error', function () {
    b.textContent = '声音失败';
    setTimeout(function () {
      a.src = '/stream?t=' + Date.now();
      a.play().catch(function () {});
      b.textContent = a.muted ? '🔊 声音' : '🔇 静音';
    }, 3000);
  });

  function mount() {
    if (!document.body) return setTimeout(mount, 300);
    document.body.appendChild(a);
    document.body.appendChild(b);
    var p = a.play();
    if (p && p.catch) p.catch(function () {});
  }
  mount();
})();
