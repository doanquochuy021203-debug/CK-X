import json
import os
import subprocess
from http.server import BaseHTTPRequestHandler, HTTPServer


def get_x11_env():
    env = os.environ.copy()
    env.setdefault("DISPLAY", ":1")
    return env


class RequestHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/restart-vnc-session':
            try:
                subprocess.Popen("vncserver -kill :1 && vncserver :1", shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                self.respond(200, {})
            except Exception as e:
                self.respond(500, {"error": str(e)})
        elif self.path == '/clipboard-read':
            try:
                result = subprocess.run(
                    ["xclip", "-o", "-selection", "clipboard"],
                    env=get_x11_env(),
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    timeout=3,
                )
                content = result.stdout.decode("utf-8", errors="replace") if result.returncode == 0 else ""
                self.respond(200, {"content": content})
            except Exception as e:
                self.respond(500, {"error": str(e)})
        else:
            self.respond(404, {"error": "Not found"})
    
    def do_POST(self):
        if self.path == '/clipboard-paste':
            content_length = int(self.headers.get('Content-Length', 0))
            post_data = self.rfile.read(content_length).decode("utf-8")
            
            try:
                data = json.loads(post_data)
                clipboard_content = data.get("content")
                if clipboard_content is None or clipboard_content == "":
                    self.respond(400, {"error": "Missing clipboard content"})
                    return
                
                proc = subprocess.Popen(
                    ["xclip", "-i", "-selection", "clipboard"],
                    env=get_x11_env(),
                    stdin=subprocess.PIPE,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
                proc.stdin.write(clipboard_content.encode("utf-8"))
                proc.stdin.close()
                
                self.respond(200, {})
            except Exception as e:
                self.respond(500, {"error": str(e)})
        else:
            self.respond(404, {"error": "Not found"})
    
    def respond(self, status_code, response_data):
        response_json = json.dumps(response_data).encode("utf-8")
        self.send_response(status_code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(response_json)))
        self.end_headers()
        self.wfile.write(response_json)

if __name__ == '__main__':
    server_address = ('0.0.0.0', 5000)
    httpd = HTTPServer(server_address, RequestHandler)
    print("Server running on port 5000...")
    httpd.serve_forever()
