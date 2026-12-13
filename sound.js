// 给 noVNC 页面加一个"声音"按钮：拉 /audio.mp3（容器里 pulse 空设备 → ffmpeg → mp3 直播）
// 浏览器不允许无声自动播放，所以必须由用户点一下
(function () {
  var a = document.createElement('audio');
  a.id = 'hl-audio';
  a.preload = 'none';
  a.volume = 0.9;
  a.style.display = 'none';

  var b = document.createElement('button');
  b.textContent = '🔊 声音';
  b.style.cssText = 'position:fixed;right:14px;bottom:14px;z-index:99999;padding:7px 14px;' +
    'border:0;border-radius:8px;background:rgba(18,34,48,.82);color:#cfeaff;' +
    'font:13px -apple-system,sans-serif;cursor:pointer;letter-spacing:.5px';

  b.onclick = function () {
    if (a.paused) {
      a.src = '/audio.mp3?t=' + Date.now();
      var p = a.play();
      if (p && p.catch) {
        p.then(function () { b.textContent = '🔇 静音'; })
         .catch(function () { b.textContent = '声音失败'; });
      } else {
        b.textContent = '🔇 静音';
      }
    } else {
      a.pause();
      b.textContent = '🔊 声音';
    }
  };

  function mount() {
    if (!document.body) return setTimeout(mount, 300);
    document.body.appendChild(a);
    document.body.appendChild(b);
  }
  mount();
})();
