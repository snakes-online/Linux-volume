"""桌面音频广播服务。

容器里的 "声卡" 是 pulse 的空设备；这里把它的 monitor 编成 AAC(ADTS)，
再用一个极简 HTTP 服务广播给任意多个客户端（浏览器、curl 都行）。

为什么不用 ffmpeg 自带的 -listen 1：那个模式一次只服务一个连接，
上一个连接没断干净时新连接就会被拒，页面就永远听不到声音。
"""
import subprocess
import socket
import threading
import time

PORT = 9100
clients = []
lock = threading.Lock()

CMD = [
    'ffmpeg', '-nostdin', '-loglevel', 'error',
    '-fflags', '+igndts', '-re',
    '-f', 's16le', '-ar', '44100', '-ac', '2', '-i', '/tmp/audio.fifo',
    '-c:a', 'libmp3lame', '-b:a', '128k', '-ar', '44100', '-ac', '2',
    '-f', 'mp3', 'pipe:1',
]


def log(msg):
    try:
        with open('/tmp/audio_srv.log', 'ab') as f:
            f.write(('[%s] %s\n' % (time.strftime('%H:%M:%S'), msg)).encode())
    except Exception:
        pass


def pump():
    while True:
        try:
            p = subprocess.Popen(CMD, stdout=subprocess.PIPE,
                                 stderr=open('/tmp/ffmpeg.log', 'ab'))
            log('ffmpeg 启动 pid=%s' % p.pid)
            while True:
                chunk = p.stdout.read(4096)
                if not chunk:
                    break
                with lock:
                    dead = []
                    framed = ('%x\r\n' % len(chunk)).encode() + chunk + b'\r\n'
                    for c in clients:
                        try:
                            c.sendall(framed)
                        except Exception:
                            dead.append(c)
                    for c in dead:
                        try:
                            clients.remove(c)
                        except ValueError:
                            pass
                        try:
                            c.close()
                        except Exception:
                            pass
            log('ffmpeg 退出 code=%s' % p.poll())
        except Exception as e:
            log('pump 异常 %r' % e)
        time.sleep(1)


def serve():
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(('127.0.0.1', PORT))
    s.listen(64)
    log('HTTP 广播服务已在 %d 监听' % PORT)
    while True:
        try:
            conn, _ = s.accept()
            conn.settimeout(3)
            try:
                conn.recv(4096)
            except Exception:
                pass
            conn.settimeout(None)
            # 必须用 chunked：Cloudflare 收到 Connection: close + 无长度 的响应时会
            # 一直缓冲不往下发，浏览器那边就永远 readyState 0
            header = (
                'HTTP/1.1 200 OK\r\n'
                'Content-Type: audio/mpeg\r\n'
                'Transfer-Encoding: chunked\r\n'
                'Cache-Control: no-store, no-transform\r\n'
                'Access-Control-Allow-Origin: *\r\n'
                'Connection: keep-alive\r\n\r\n'
            )
            conn.sendall(header.encode())
            with lock:
                clients.append(conn)
            log('客户端接入，当前 %d' % len(clients))
        except Exception as e:
            log('accept 异常 %r' % e)


threading.Thread(target=pump, daemon=True).start()
serve()
