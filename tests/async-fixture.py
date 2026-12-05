#!/usr/bin/env python3
"""Native async image acceptance through local TLS and a synthetic Key."""
import argparse
import datetime as dt
import hashlib
import http.server
import json
import os
import pathlib
import re
import shutil
import socket
import socketserver
import ssl
import struct
import subprocess
import tempfile
import threading
import time
import zlib

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID

HOST = 'api.usegoodai.com'
FAKE_KEY = 'sk-async-local-fixture-only-000000'
TASK = 'imgtask_' + 'a'*32
POLL = f'/v1/images/tasks/{TASK}'
CONTENT = POLL + '/content/0?token=fixture-only'


def png():
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind+data))
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>2I5B', 32,32,8,2,0,0,0)) + chunk(b'IDAT', zlib.compress((b'\0'+b'\xa5\x3b\x1c'*32)*32)) + chunk(b'IEND', b'')


def serve(server):
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server


def certificates(path):
    now = dt.datetime.now(dt.timezone.utc)
    ca_key = ec.generate_private_key(ec.SECP256R1())
    key = ec.generate_private_key(ec.SECP256R1())
    ca_name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, 'UseGoodAI async acceptance fixture')])
    common = x509.CertificateBuilder().not_valid_before(now-dt.timedelta(minutes=5)).not_valid_after(now+dt.timedelta(days=1))
    ca = common.subject_name(ca_name).issuer_name(ca_name).public_key(ca_key.public_key()).serial_number(x509.random_serial_number()).add_extension(x509.BasicConstraints(ca=True,path_length=0), critical=True).sign(ca_key,hashes.SHA256())
    cert = common.subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME,HOST)])).issuer_name(ca_name).public_key(key.public_key()).serial_number(x509.random_serial_number()).add_extension(x509.SubjectAlternativeName([x509.DNSName(HOST), x509.DNSName('localhost')]),critical=False).add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.SERVER_AUTH]),critical=False).sign(ca_key,hashes.SHA256())
    ca_file, cert_file, key_file = [path / name for name in ('root.pem','leaf.pem','tls-key.pem')]
    ca_file.write_bytes(ca.public_bytes(serialization.Encoding.PEM))
    cert_file.write_bytes(cert.public_bytes(serialization.Encoding.PEM))
    key_file.write_bytes(key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(cert_file, key_file)
    return ca_file, context


class Proxy(socketserver.ThreadingTCPServer):
    daemon_threads = True
    allow_reuse_address = True


class Connect(socketserver.StreamRequestHandler):
    def handle(self):
        first = self.rfile.readline(4096)
        while (line := self.rfile.readline(4096)) not in (b'', b'\r\n'):
            pass
        if first != f'CONNECT {HOST}:443 HTTP/1.1\r\n'.encode():
            self.wfile.write(b'HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n')
            return
        self.wfile.write(b'HTTP/1.1 200 Connection Established\r\n\r\n')
        with self.server.context.wrap_socket(self.request,server_side=True) as tls:
            self.server.handler(tls, self.client_address, self.server)


class Fixture:
    download = png()

    def __init__(self, delay):
        self.delay = delay
        self.posts = []
        self.polls = 0
        self.downloads = []
        self.created = 0
        self.start = 0
        self.finished = 0

    def handler(self):
        state = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def body(self, status, data, mime='application/json'):
                data = json.dumps(data).encode() if isinstance(data,dict) else data
                self.send_response(status)
                self.send_header('Content-Type', mime)
                self.send_header('Content-Length', str(len(data)))
                self.end_headers()
                self.wfile.write(data)

            def do_POST(self):
                length = int(self.headers.get('Content-Length',0))
                body = self.rfile.read(length)
                mime = self.headers.get('Content-Type','')
                key_ok = self.headers.get('Authorization') == f'Bearer {FAKE_KEY}'
                state.posts.append({'route': self.path, 'multipart':mime.startswith('multipart/form-data;'), 'has_image':b'name="image' in body and Fixture.download in body, 'correct_key':key_ok})
                if not key_ok or self.path not in ('/v1/images/generations/async', '/v1/images/edits/async') or len(state.posts) != 1:
                    self.body(400, {'error':{'message':'unexpected submission'}})
                    return
                state.start = time.monotonic()
                state.created = int(time.time())
                self.body(202, {'task_id':TASK,'status':'processing','poll_url':POLL})

            def do_GET(self):
                if self.path == POLL and self.headers.get('Authorization') == f'Bearer {FAKE_KEY}':
                    state.polls += 1
                    if state.polls == 2:
                        self.body(503, {'error':{'message':'temporary query error'}})
                        return
                    if time.monotonic()-state.start < state.delay:
                        self.body(200, {'task_id':TASK,'status':'processing'})
                        return
                    if not state.finished:
                        state.finished = int(time.time())
                    self.body(200, {'task_id':TASK, 'status':'completed', 'result_expires_at':state.finished+3600,
                                    'result':{'data':[{'url':f'https://{HOST}{CONTENT}'}]}})
                    return
                if self.path == CONTENT and not self.headers.get('Authorization'):
                    state.downloads.append({'route_matches':True, 'authorized_by_url':True})
                    if len(state.downloads) == 1:
                        self.send_response(200)
                        self.send_header('Content-Type', 'image/png')
                        self.send_header('Content-Length', str(len(state.download)))
                        self.end_headers()
                        self.wfile.write(state.download[:len(state.download)//2])
                        self.wfile.flush()
                        self.connection.shutdown(socket.SHUT_RDWR)
                        self.close_connection = True
                    else:
                        self.body(200, state.download,'image/png')
                    return
                self.body(404, {'error':{'message':'unexpected request'}})
        return Handler


def install(candidate, home, env):
    env = dict(env, CODEX_HOME=str(home))
    candidate.chmod(0o700)
    setup = subprocess.run([str(candidate),'install'],input='\n',text=True,capture_output=True,env=env,timeout=60)
    if setup.returncode:
        raise RuntimeError(setup.stdout[-500:]+setup.stderr[-500:])
    bin_dir = home / 'tools/usegoodai-imagines-tool'
    (bin_dir/'api-key').write_text(FAKE_KEY+'\n')
    tool = bin_dir / ('usegoodai-imagines-tool.exe' if os.name=='nt' else 'usegoodai-imagines-tool')
    return tool, env


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--tool', type=pathlib.Path, required=True)
    parser.add_argument('--output', type=pathlib.Path, required=True)
    parser.add_argument('--duration',type=int,default=420)
    parser.add_argument('--edit',action='store_true')
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True,exist_ok=True)
    fixture = Fixture(args.duration)
    report = {'duration_expected':args.duration,'platform':os.name,'candidate_sha256':hashlib.sha256(args.tool.read_bytes()).hexdigest()}
    try:
        with tempfile.TemporaryDirectory(dir=output) as work:
            work = pathlib.Path(work)
            ca, context = certificates(work)
            proxy = Proxy(('127.0.0.1',0),Connect)
            proxy.handler, proxy.context = fixture.handler(), context
            serve(proxy)
            if os.name=='nt':
                subprocess.run(['certutil','-addstore','-f','Root',str(ca)],check=True,stdout=subprocess.DEVNULL)
            elif os.uname().sysname=='Darwin':
                subprocess.run(['sudo','security','add-trusted-cert','-d','-r','trustRoot','-k','/Library/Keychains/System.keychain',str(ca)],check=True)
            address = f'http://127.0.0.1:{proxy.server_address[1]}'
            env = {**os.environ,'SSL_CERT_FILE':str(ca),'HTTPS_PROXY':address,'https_proxy':address,'NO_PROXY':'','no_proxy':''}
            candidate = work / args.tool.name
            shutil.copyfile(args.tool,candidate)
            tool, env = install(candidate, work/'codex',env)
            report['version'] = subprocess.check_output([str(tool),'version'],text=True,env=env).strip()
            images = output / '已保存 图片'
            command = [str(tool), 'edit' if args.edit else 'generate', '--model','gpt-image-2.6-flare','--prompt','异步验收','--size','2048x2048','--quality','high','--output-name','原图','--output-dir',str(images),'--task-tag','test-native-async-20261202']
            if args.edit:
                source = work / '参考 图.png'
                source.write_bytes(fixture.download)
                command += ['--image',str(source)]
            started=time.monotonic()
            print(f"Starting V{report['version']} {command[1]} fixture ({args.duration}s)",flush=True)
            try:
                result=subprocess.run(command,env=env,capture_output=True,text=True,encoding='utf-8',errors='replace',timeout=args.duration+85)
            finally:
                proxy.shutdown()
            report['elapsed']=round(time.monotonic()-started,2)
            report['stderr']=result.stderr
            if result.returncode:
                raise RuntimeError(result.stdout[-1500:])
            data=json.loads(result.stdout)
            report['result']={k:data.get(k) for k in ('ok','task_ids','output_count')}
            assert data.get('task_ids')==[TASK] and data.get('output_count')==1
            assert pathlib.Path(data['output_file']).read_bytes()==fixture.download
            assert len(fixture.posts)==1 and fixture.posts[0]['correct_key']
            if args.edit:
                assert fixture.posts[0]['multipart'] and fixture.posts[0]['has_image']
            assert len(fixture.downloads)==2 and report['elapsed'] >= args.duration
            report['ok']=True
    finally:
        report.update(posts=fixture.posts, polls=fixture.polls, downloads=fixture.downloads)
        (output/'report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
        print(json.dumps({k:v for k,v in report.items() if k!='stderr'},ensure_ascii=False),flush=True)


if __name__=='__main__':
    main()
