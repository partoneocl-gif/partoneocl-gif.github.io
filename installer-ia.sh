set -e
if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi
apt-get update -y
apt-get install -y python3-venv python3-pip openssl
mkdir -p /opt/swapcut
python3 -m venv /opt/swapcut/venv
/opt/swapcut/venv/bin/pip install --upgrade pip
/opt/swapcut/venv/bin/pip install "rembg[cpu]" pillow
/opt/swapcut/venv/bin/python -c "from rembg import new_session; new_session('u2netp')"
cat > /opt/swapcut/server.py <<'EOF'
import hmac
import io
import os
from http.server import BaseHTTPRequestHandler, HTTPServer

from PIL import Image
from rembg import new_session, remove

KEY = open('/opt/swapcut/key').read().strip()
SESSION = new_session('u2netp')


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        if self.path != '/cut' or not hmac.compare_digest(self.headers.get('X-Swap-Key', ''), KEY):
            self.send_response(403)
            self.end_headers()
            return
        size = int(self.headers.get('Content-Length', '0'))
        if size <= 0 or size > 8000000:
            self.send_response(413)
            self.end_headers()
            return
        try:
            img = Image.open(io.BytesIO(self.rfile.read(size))).convert('RGB')
            img.thumbnail((1024, 1024))
            mask = remove(img, session=SESSION, only_mask=True, post_process_mask=True)
            buf = io.BytesIO()
            mask.convert('L').save(buf, 'PNG')
            out = buf.getvalue()
            self.send_response(200)
            self.send_header('Content-Type', 'image/png')
            self.send_header('Content-Length', str(len(out)))
            self.end_headers()
            self.wfile.write(out)
        except Exception:
            self.send_response(500)
            self.end_headers()

    def log_message(self, *args):
        pass


HTTPServer(('0.0.0.0', 7000), Handler).serve_forever()
EOF
[ -f /opt/swapcut/key ] || openssl rand -hex 24 > /opt/swapcut/key
chmod 600 /opt/swapcut/key
cat > /etc/systemd/system/swapcut.service <<'EOF'
[Unit]
Description=Swap decoupe IA
After=network.target

[Service]
ExecStart=/opt/swapcut/venv/bin/python /opt/swapcut/server.py
Restart=always
Nice=10
MemoryMax=750M

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now swapcut
if command -v ufw >/dev/null && ufw status | grep -q active; then ufw allow 7000/tcp; fi
sleep 3
systemctl is-active swapcut && echo "IA de decoupe installee." && echo "Ta cle (a mettre dans Supabase, ne la partage avec personne) :" && cat /opt/swapcut/key
