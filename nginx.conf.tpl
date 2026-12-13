# Hostless 只暴露一个端口，所以用 nginx 当唯一入口：
#   /            -> noVNC 静态文件
#   /websockify  -> websockify(6080) -> x11vnc(5900)
#   /audio.mp3   -> ffmpeg 的 HTTP 直播(9100)，pulse 空设备的声音
user root;
worker_processes 1;
pid /tmp/nginx.pid;
error_log /tmp/nginx-error.log warn;

events { worker_connections 256; }

http {
  include /etc/nginx/mime.types;
  default_type application/octet-stream;
  access_log off;
  client_body_temp_path /tmp/nginx-body;
  proxy_temp_path /tmp/nginx-proxy;
  fastcgi_temp_path /tmp/nginx-fcgi;
  uwsgi_temp_path /tmp/nginx-uwsgi;
  scgi_temp_path /tmp/nginx-scgi;

  map $http_upgrade $connection_upgrade {
    default upgrade;
    ''      close;
  }

  server {
    listen __PORT__;
    root /usr/share/novnc;

    location / {
      index index.html;
      try_files $uri $uri/ =404;
    }

    # HTML 一律不缓存：Cloudflare 默认会给静态文件加 4 小时缓存，
    # 改了页面用户也看不到
    location ~* \.html$ {
      add_header Cache-Control "no-store, must-revalidate" always;
      try_files $uri =404;
    }

    location ~* \.js$ {
      add_header Cache-Control "no-cache" always;
      try_files $uri =404;
    }

    location /websockify {
      proxy_pass http://127.0.0.1:6080;
      proxy_http_version 1.1;
      proxy_set_header Upgrade $http_upgrade;
      proxy_set_header Connection $connection_upgrade;
      proxy_set_header Host $host;
      proxy_read_timeout 3600s;
      proxy_send_timeout 3600s;
      proxy_buffering off;
    }


    # HLS 分片：Cloudflare 对短请求+有长度的文件完全兼容，适合实时音频
    location /diag/ {
        alias /tmp/diag/;
        add_header Cache-Control "no-cache, no-store";
        autoindex on;
    }

    location /hls/ {
      alias /tmp/hls/;
      add_header Cache-Control "no-cache, no-store" always;
      types { application/vnd.apple.mpegurl m3u8; video/mp2t ts; }
      add_header Access-Control-Allow-Origin * always;
    }

    # 注意：不能叫 /audio.mp3。Cloudflare 会把 .mp3 当静态资源缓存，
    # 流式响应会被它截住/存半截，浏览器就播不出来
    location = /stream {
      proxy_pass http://127.0.0.1:9100/;
      proxy_http_version 1.1;
      proxy_set_header Connection "";
      # ffmpeg 的 HTTP 输出经常不带 Content-Type，浏览器会把流当文件下载；
      # 这里强行写成 audio/mpeg，Chromium 才会边下边播
      proxy_hide_header Content-Type;
      add_header Content-Type "audio/mpeg" always;
      add_header Cache-Control "no-store, no-transform" always;
      proxy_buffering off;
      proxy_read_timeout 3600s;
    }
  }
}
