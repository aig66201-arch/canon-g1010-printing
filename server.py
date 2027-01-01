#!/usr/bin/env python3
"""Loopback-only local web controller for the existing Canon G1010 scripts."""
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path
from email.parser import BytesParser
from email.policy import default
import json, os, re, time, uuid, subprocess, threading, mimetypes, signal, sys

BASE = Path(__file__).resolve().parent
PUBLIC = BASE / 'public'
JOBS = BASE / 'jobs'
DOCS = BASE / 'documents'
JOBS.mkdir(exist_ok=True)
DOCS.mkdir(exist_ok=True)
HOST = '127.0.0.1'
PORT = int(os.environ.get('CANON_WEB_PORT', '8765'))
MAX_UPLOAD = 100 * 1024 * 1024
LOCK = threading.RLock()
PROCS = {}
REQUESTS = {}


def read_json(path, default=None):
    try: return json.loads(path.read_text(encoding='utf-8'))
    except Exception: return {} if default is None else default


def write_json(path, data):
    tmp = path.with_suffix(path.suffix + '.tmp')
    tmp.write_text(json.dumps(data, ensure_ascii=False), encoding='utf-8')
    os.replace(tmp, path)


def job_dir(job_id):
    if not re.fullmatch(r'[a-f0-9]{32}', job_id): return None
    p = JOBS / job_id
    return p if p.is_dir() else None


def validate_pdf(path):
    with path.open('rb') as f:
        if f.read(5) != b'%PDF-': raise ValueError('The uploaded file is not a PDF document.')
    # Validate with the existing Debian/Ghostscript environment used by the print engine.
    cmd = ['proot-distro', 'login', 'debian', '--bind', f'{path}:/tmp/canon-upload-check.pdf', '--', 'bash', '-lc',
           'gs -q -dNODISPLAY -c "(/tmp/canon-upload-check.pdf) (r) file runpdfbegin pdfpagecount = quit"']
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    except FileNotFoundError: raise ValueError('proot-distro is missing from Termux.')
    except subprocess.TimeoutExpired: raise ValueError('PDF validation timed out.')
    if r.returncode != 0: raise ValueError('Ghostscript could not read this PDF.')
    nums = re.findall(r'\b\d+\b', r.stdout)
    if not nums or int(nums[-1]) < 1: raise ValueError('The PDF contains no readable pages.')
    return int(nums[-1])


def update_runtime(job_id):
    d = job_dir(job_id)
    if not d: return None
    status = read_json(d / 'status.json')
    proc = PROCS.get(job_id)
    pid = proc.pid if proc else status.get('pid')
    alive = False
    if pid:
        try: os.kill(int(pid), 0); alive = True
        except (ProcessLookupError, PermissionError, ValueError): alive = False
    if proc and proc.poll() is not None and status.get('state') not in ('completed','failed','cancelled'):
        code = proc.returncode
        status['state'] = 'completed' if code == 0 else ('cancelled' if (d/'cancel').exists() else 'failed')
        status['stage'] = status['state']
        status['detail'] = ('USB payload transmission finished; physical print completion is not confirmed.' if code == 0 else 'Printing process stopped. Check job log and printer output.')
        status['exit_code'] = code
        status['completed_at'] = time.time()
        write_json(d/'status.json', status)
        PROCS.pop(job_id, None)
    elif proc is None and status.get('state') not in ('completed','failed','cancelled','interrupted') and pid and not alive:
        status.update(state='interrupted',stage='interrupted',detail='Printing process ended while the server was unavailable. Physical output may be partial.',completed_at=time.time())
        write_json(d/'status.json',status)
    progress = d/'progress.txt'
    if progress.exists():
        try:
            line = progress.read_text(errors='replace').strip()
            m = re.search(r'([\d,]+)\s*/\s*([\d,]+)\s*bytes', line)
            if m:
                sent, total = (int(x.replace(',','')) for x in m.groups())
                status.update(bytes_sent=sent, total_bytes=total, percent=round(sent*100/total,2) if total else 0)
                cm = re.search(r'Copy\s+(\d+)\s+of\s+(\d+)', line)
                if cm: status.update(copy=int(cm.group(1)), copies=int(cm.group(2)))
                status['progress_line'] = line
                write_json(d/'status.json', status)
        except Exception: pass
    return read_json(d/'status.json')


class Handler(BaseHTTPRequestHandler):
    server_version = 'CanonLocalPrint/1.0'
    def log_message(self, fmt, *args):
        # Local service log only; avoid exposing uploaded data.
        sys.stderr.write('[canon-web] ' + fmt % args + '\n')

    def send_json(self, code, obj):
        raw = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code); self.send_header('Content-Type','application/json; charset=utf-8')
        self.send_header('Content-Length',str(len(raw))); self.send_header('Cache-Control','no-store'); self.end_headers(); self.wfile.write(raw)

    def body(self):
        n = int(self.headers.get('Content-Length','0'))
        if n < 0 or n > MAX_UPLOAD + 1024*1024: raise ValueError('Upload is too large (maximum 100 MB).')
        return self.rfile.read(n)

    def local_host_only(self):
        host=self.headers.get('Host','').split(':')[0].lower()
        origin=self.headers.get('Origin')
        allowed=('http://127.0.0.1:8765','http://localhost:8765')
        return host in ('127.0.0.1','localhost') and (origin is None or origin in allowed)

    def do_GET(self):
        if not self.local_host_only(): return self.send_json(403,{'error':'Loopback access only.'})
        if self.path in ('/', '/index.html'):
            p = PUBLIC/'index.html'; data=p.read_bytes(); self.send_response(200)
            self.send_header('Content-Type','text/html; charset=utf-8'); self.send_header('Content-Length',str(len(data))); self.end_headers(); self.wfile.write(data); return
        if self.path.startswith('/api/jobs/'):
            parts=self.path.strip('/').split('/')
            if len(parts)==3:
                st=update_runtime(parts[2]); return self.send_json(200,st) if st else self.send_json(404,{'error':'Job not found.'})
            if len(parts)==4 and parts[3]=='log':
                d=job_dir(parts[2]);
                if not d: return self.send_json(404,{'error':'Job not found.'})
                p=d/'job.log'; raw=p.read_text(errors='replace')[-16000:] if p.exists() else ''
                raw='\n'.join(line for line in raw.splitlines() if not line.lstrip().startswith('proot warning:'))
                if 'Traceback (most recent call last)' in raw or 'ModuleNotFoundError' in raw:
                    raw='PDF preparation could not be completed. The printing service encountered a dependency or processing issue. Please run `canon update` to repair the installation, then retry.'
                return self.send_json(200,{'log':raw or 'No additional job details are available.'})
        if self.path=='/api/health': return self.send_json(200,{'ok':True,'host':HOST,'port':PORT})
        self.send_error(404)

    def do_DELETE(self):
        if not self.local_host_only(): return self.send_json(403,{'error':'Loopback access only.'})
        m=re.fullmatch(r'/api/documents/([a-f0-9]{32})',self.path)
        if not m: return self.send_json(404,{'error':'Unknown endpoint.'})
        d=DOCS/m.group(1)
        if not d.is_dir(): return self.send_json(404,{'error':'Document not found.'})
        # Keep source documents referenced by any retained job.
        for jd in JOBS.iterdir():
            meta=read_json(jd/'job.json') if jd.is_dir() else {}
            if meta.get('document_id')==m.group(1): return self.send_json(409,{'error':'This document is referenced by a print job and was retained.'})
        import shutil; shutil.rmtree(d)
        return self.send_json(200,{'ok':True})

    def do_POST(self):
        if not self.local_host_only(): return self.send_json(403,{'error':'Loopback access only.'})
        try:
            if self.path == '/api/documents': return self.upload_document()
            if self.path == '/api/jobs': return self.create_job()
            m=re.fullmatch(r'/api/jobs/([a-f0-9]{32})/(continue|cancel)',self.path)
            if m: return self.job_action(m.group(1),m.group(2))
            self.send_json(404,{'error':'Unknown endpoint.'})
        except ValueError as e: self.send_json(400,{'error':str(e)})
        except Exception: self.send_json(500,{'error':'The request could not be completed due to a local printing service issue. Please restart the service and try again.'})

    def parse_multipart(self):
        ctype=self.headers.get('Content-Type','')
        if 'multipart/form-data' not in ctype: raise ValueError('Expected a PDF upload form.')
        raw=self.body()
        msg=BytesParser(policy=default).parsebytes(('Content-Type: '+ctype+'\r\nMIME-Version: 1.0\r\n\r\n').encode()+raw)
        fields={}; filepart=None; filename='document.pdf'
        for part in msg.iter_parts():
            name=part.get_param('name',header='content-disposition')
            if name=='file': filepart=part; filename=part.get_filename() or filename
            elif name: fields[name]=part.get_content().strip() if isinstance(part.get_content(),str) else str(part.get_content())
        if filepart is None: raise ValueError('Choose a PDF document first.')
        payload=filepart.get_payload(decode=True) or b''
        if not payload or len(payload)>MAX_UPLOAD: raise ValueError('PDF is empty or exceeds the 100 MB upload limit.')
        return filename,payload,fields

    def upload_document(self):
        filename,payload,_=self.parse_multipart()
        did=uuid.uuid4().hex
        safe_name=re.sub(r'[^A-Za-z0-9._-]+','_',Path(filename).name)[:100] or 'document.pdf'
        d=DOCS/did; d.mkdir(mode=0o700)
        pdf=d/'source.pdf'; pdf.write_bytes(payload); os.chmod(pdf,0o600)
        try: pages=validate_pdf(pdf)
        except Exception:
            import shutil; shutil.rmtree(d,ignore_errors=True); raise
        meta={'id':did,'filename':safe_name,'size':len(payload),'page_count':pages,'created_at':time.time()}
        write_json(d/'document.json',meta)
        return self.send_json(201,meta)

    def create_job(self):
        if 'application/json' not in self.headers.get('Content-Type','').lower(): raise ValueError('Expected a JSON job request.')
        try: data=json.loads(self.body().decode('utf-8'))
        except Exception: raise ValueError('Invalid job request.')
        did=str(data.get('document_id',''))
        if not re.fullmatch(r'[a-f0-9]{32}',did): raise ValueError('Upload a PDF before starting a print job.')
        docdir=DOCS/did
        docmeta=read_json(docdir/'document.json',None)
        if not docmeta or not (docdir/'source.pdf').is_file(): raise ValueError('Uploaded document was not found. Please select it again.')
        mode=str(data.get('mode','normal')); quality=str(data.get('quality','1')); color=str(data.get('color','1')); copies=str(data.get('copies','1')); pages=str(data.get('pages','all')).strip() or 'all'
        if mode not in ('normal','manual','booklet'): raise ValueError('Invalid printing mode.')
        if quality not in ('1','2','3') or color not in ('1','2','3'): raise ValueError('Invalid quality or color setting.')
        if not copies.isdigit() or not 1<=int(copies)<=99: raise ValueError('Copies must be between 1 and 99.')
        if len(pages)>500 or not re.fullmatch(r'all|\d+(?:\s*-\s*\d+)?(?:\s*,\s*\d+(?:\s*-\s*\d+)?)*',pages,re.I): raise ValueError('Invalid page selection.')
        reqid=str(data.get('request_id',''))
        with LOCK:
            if reqid:
                old=REQUESTS.get(reqid)
                if not old:
                    for existing in JOBS.iterdir():
                        if existing.is_dir() and read_json(existing/'job.json').get('request_id') == reqid:
                            old=existing.name; REQUESTS[reqid]=old; break
                if old:
                    st=update_runtime(old)
                    if st: return self.send_json(200,st)
            jid=uuid.uuid4().hex; d=JOBS/jid; d.mkdir(mode=0o700)
            pdf=d/'source.pdf'
            # Isolated job copy prevents later document replacement from affecting an active job.
            import shutil; shutil.copyfile(docdir/'source.pdf',pdf); os.chmod(pdf,0o600)
            checker=['proot-distro','login','debian','--bind',f'{BASE / "booklet_impose.py"}:/tmp/canon-impose.py','--bind',f'{pdf}:/tmp/canon-check.pdf','--','python3','/tmp/canon-impose.py',mode,'/tmp/canon-check.pdf',pages,'/tmp/canon-front.pdf','/tmp/canon-back.pdf']
            vr=subprocess.run(checker,capture_output=True,text=True,timeout=90)
            if vr.returncode:
                import shutil; shutil.rmtree(d,ignore_errors=True)
                diagnostic = (vr.stderr or '') + '\n' + (vr.stdout or '')
                if 'No module named' in diagnostic and 'pypdf' in diagnostic:
                    raise ValueError('PDF preparation is temporarily unavailable because a required component is not installed. Please run `canon update` to repair the printing dependencies, then try again.')
                if 'Traceback (most recent call last)' in diagnostic or 'proot warning:' in diagnostic:
                    raise ValueError('PDF preparation could not be completed. Please check the PDF and printing dependencies, then try again.')
                message = next((line.strip() for line in reversed(diagnostic.splitlines()) if line.strip() and not line.lstrip().startswith('proot warning:')), '')
                raise ValueError(message[:240] or 'PDF preparation could not be completed. Please try again.')
            meta={'id':jid,'request_id':reqid,'document_id':did,'filename':docmeta['filename'],'mode':mode,'pages':pages,'quality':quality,'color':color,'copies':int(copies),'page_count':docmeta['page_count'],'created_at':time.time()}
            write_json(d/'job.json',meta)
            status={**meta,'state':'queued','stage':'queued','detail':'Job accepted; waiting for printing engine.','bytes_sent':0,'total_bytes':0,'percent':0}
            write_json(d/'status.json',status)
            log=open(d/'job.log','ab',buffering=0)
            env=os.environ.copy(); env['CANON_WEB_JOB_DIR']=str(d)
            proc=subprocess.Popen(['bash',str(BASE/'booklet_print.sh'),str(pdf)],cwd=str(BASE),env=env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
            log.close(); PROCS[jid]=proc
            status['pid']=proc.pid; write_json(d/'status.json',status)
            if reqid: REQUESTS[reqid]=jid
            return self.send_json(202,status)

    def job_action(self,jid,action):
        d=job_dir(jid)
        if not d: return self.send_json(404,{'error':'Job not found.'})
        with LOCK:
            st=update_runtime(jid)
            if action=='continue':
                if st.get('stage')!='waiting_reinsertion' or st.get('state') in ('completed','failed','cancelled'):
                    return self.send_json(409,{'error':'This job is not waiting for paper reinsertion confirmation.'})
                if (d/'continue').exists(): return self.send_json(409,{'error':'Continuation was already requested.'})
                (d/'continue').write_text('confirmed',encoding='utf-8')
                st.update(state='running',stage='back_pass_queued',detail='Back-side pass confirmed by browser.'); write_json(d/'status.json',st)
            else:
                if st.get('state') in ('completed','failed','cancelled'): return self.send_json(409,{'error':'Job is already finished.'})
                (d/'cancel').write_text('cancel',encoding='utf-8')
                proc=PROCS.get(jid)
                pid=proc.pid if proc else st.get('pid')
                if pid:
                    try: os.killpg(int(pid),signal.SIGTERM)
                    except ProcessLookupError: pass
                st.update(state='cancelled',stage='cancelled',detail='Cancellation requested. Pages already sent cannot be recalled.'); write_json(d/'status.json',st)
            return self.send_json(200,st)


def main():
    if not (BASE/'booklet_print.sh').is_file(): raise SystemExit('booklet_print.sh is missing.')
    # A restarted server must never silently resume a physical print operation.
    for d in JOBS.iterdir():
        if d.is_dir():
            st=read_json(d/'status.json')
            if st.get('state') in ('queued','running') or st.get('stage') in ('waiting_usb','rendering','sending','waiting_reinsertion','back_pass_queued'):
                pid=st.get('pid'); alive=False
                if pid:
                    try: os.kill(int(pid),0); alive=True
                    except (ProcessLookupError,PermissionError,ValueError): alive=False
                if not alive:
                    st.update(state='interrupted',stage='interrupted',detail='Server restarted and the print process is no longer running. Job was not resumed to avoid duplicate printing.')
                    write_json(d/'status.json',st)
    httpd=ThreadingHTTPServer((HOST,PORT),Handler)
    print(f'Canon G1010 local print server: http://{HOST}:{PORT}',flush=True)
    print('Press Ctrl+C to stop the server. Active child print jobs are not automatically killed.',flush=True)
    httpd.serve_forever()

if __name__=='__main__': main()
