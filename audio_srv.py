"""桌面音频：容器里的假声卡(FIFO) -> AAC -> HLS 分片。

为什么不用"一条长连接边下边播"：这个域名前面有 Cloudflare，
它对无长度的流式响应会一直缓冲，浏览器那边永远 readyState 0。
HLS 是普通短请求 + 有长度的分片文件，CF 完全兼容。
"""
import subprocess
import os
import time

os.makedirs('/tmp/hls', exist_ok=True)

CMD = [
    'ffmpeg', '-nostdin', '-loglevel', 'error',
    '-re', '-f', 's16le', '-ar', '44100', '-ac', '2', '-i', '/tmp/audio.fifo',
    '-c:a', 'aac', '-b:a', '128k', '-ar', '44100', '-ac', '2',
    '-f', 'hls',
    '-hls_time', '1',
    '-hls_list_size', '5',
    '-hls_flags', 'delete_segments+omit_endlist+independent_segments',
    '-hls_segment_filename', '/tmp/hls/seg%04d.ts',
    '/tmp/hls/index.m3u8',
]


def log(msg):
    try:
        with open('/tmp/audio_srv.log', 'ab') as f:
            f.write(('[%s] %s\n' % (time.strftime('%H:%M:%S'), msg)).encode())
    except Exception:
        pass


log('HLS 编码器启动')
while True:
    try:
        p = subprocess.Popen(CMD, stderr=open('/tmp/ffmpeg.log', 'ab'))
        log('ffmpeg 启动 pid=%s' % p.pid)
        p.wait()
        log('ffmpeg 退出 code=%s' % p.returncode)
    except Exception as e:
        log('异常 %r' % e)
    time.sleep(1)
