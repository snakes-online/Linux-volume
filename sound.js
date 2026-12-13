// 桌面声音：容器里假声卡(FIFO) -> AAC -> HLS 分片，页面用 hls.js 播
// 用 HLS 而不是长连接流，是因为 Cloudflare 会把无长度的流式响应一直缓冲，浏览器收不到数据
(function () {
  var a = document.createElement('audio');
  a.id = 'hl-audio';
  a.autoplay = true;
  a.muted = true;
  a.volume = 0.9;
  a.style.display = 'none';

  var b = document.createElement('button');
  b.id = 'hl-sound-btn';
  b.textContent = '🔊 声音';
  b.style.cssText = 'position:fixed;right:14px;bottom:14px;z-index:2147483647;padding:7px 14px;' +
    'border:0;border-radius:8px;background:rgba(18,34,48,.82);color:#cfeaff;' +
    'font:13px -apple-system,sans-serif;cursor:pointer;letter-spacing:.5px';

  var hls = null;
  var tries = 0;

  function label() {
    b.textContent = a.muted ? '🔊 声音' : '🔇 静音';
  }

  function attach() {
    if (!window.Hls || !window.Hls.isSupported()) {
      a.src = '/hls/index.m3u8?t=' + Date.now();
      a.play().catch(function () {});
      return;
    }
    if (hls) { try { hls.destroy(); } catch (e) {} }
    hls = new window.Hls({
      lowLatencyMode: true,
      liveSyncDurationCount: 2,
      liveMaxLatencyDurationCount: 5,
      enableWorker: false,
    });
    hls.loadSource('/hls/index.m3u8?t=' + Date.now());
    hls.attachMedia(a);
    hls.on(window.Hls.Events.MANIFEST_PARSED, function () {
      a.play().catch(function () {});
    });
    hls.on(window.Hls.Events.ERROR, function (e, data) {
      if (!data || !data.fatal) return;
      tries++;
      if (tries > 8) return;
      setTimeout(function () {
        a.muted = a.muted; // 保持用户选择
        attach();
      }, 1500);
    });
  }

  b.onclick = function () {
    a.muted = !a.muted;
    if (!a.muted && a.paused) { a.play().catch(function () {}); }
    label();
  };

  a.addEventListener('playing', label);
  a.addEventListener('volumechange', label);

  function boot() {
    var s = document.createElement('script');
    s.src = 'hls.min.js';
    s.onload = attach;
    s.onerror = attach;
    document.head.appendChild(s);
  }

  function mount() {
    if (!document.body) return setTimeout(mount, 300);
    document.body.appendChild(a);
    document.body.appendChild(b);
    label();
    boot();
  }
  mount();
})();
