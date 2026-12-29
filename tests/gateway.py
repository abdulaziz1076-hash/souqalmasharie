"""Local stand-in for Supabase (testing only): /rest/v1 emulated in-process, /auth/v1 and /storage/v1 mocked, / -> static site.
Testing only. Usage: python3 gateway.py <site_dir> [port]"""
import base64, hashlib, hmac, json, os, sys, time, uuid, mimetypes, urllib.request, urllib.error
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse, parse_qs, unquote
import psycopg2

SECRET = b'local-test-secret-at-least-32-characters!!'
SITE = sys.argv[1] if len(sys.argv) > 1 else '.'
PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 8800
PGRST = 'http://127.0.0.1:3000'
FILES = os.environ.get('FILES', '/tmp/souq-test-files')
AUTOCONFIRM = os.environ.get('AUTOCONFIRM') == '1'
os.makedirs(FILES, exist_ok=True)

def b64(b): return base64.urlsafe_b64encode(b).rstrip(b'=').decode()
def ub64(s): return base64.urlsafe_b64decode(s + '=' * (-len(s) % 4))
def jwt(payload):
    h = b64(json.dumps({'alg': 'HS256', 'typ': 'JWT'}).encode()); p = b64(json.dumps(payload).encode())
    s = b64(hmac.new(SECRET, f'{h}.{p}'.encode(), hashlib.sha256).digest())
    return f'{h}.{p}.{s}'
def verify(tok):
    try:
        h, p, s = tok.split('.')
        if not hmac.compare_digest(b64(hmac.new(SECRET, f'{h}.{p}'.encode(), hashlib.sha256).digest()), s): return None
        c = json.loads(ub64(p))
        if c.get('exp', 1e12) < time.time(): return None
        return c
    except Exception: return None

ANON = jwt({'role': 'anon', 'iss': 'local', 'exp': 4102444800})
def db():
    c = psycopg2.connect(dbname=os.environ.get('DB','souq3'), user=os.environ.get('PGUSER', 'root'), host='/var/run/postgresql'); c.autocommit = True; return c
def pwhash(p): return hashlib.sha256(('salt' + p).encode()).hexdigest()

def user_json(row):
    uid, email, meta, confirmed, created = row
    return {'id': str(uid), 'aud': 'authenticated', 'role': 'authenticated', 'email': email,
            'email_confirmed_at': confirmed.isoformat() if confirmed else None,
            'user_metadata': meta or {}, 'app_metadata': {'provider': 'email'}, 'created_at': created.isoformat()}

def factors(uid):
    c = db().cursor(); c.execute('select id, friendly_name, factor_type, status, created_at from auth.mfa_factors where user_id=%s', (uid,))
    return [{'id': str(a), 'friendly_name': b, 'factor_type': t, 'status': s, 'created_at': d.isoformat(), 'updated_at': d.isoformat()} for a, b, t, s, d in c.fetchall()]
AAL2 = set()
def session_for(row, aal='aal1'):
    u = user_json(row); u['factors'] = factors(u['id'])
    exp = int(time.time()) + 3600
    tok = jwt({'sub': u['id'], 'role': 'authenticated', 'email': u['email'], 'aud': 'authenticated', 'exp': exp, 'aal': aal, 'amr': [{'method': 'password', 'timestamp': exp}]})
    return {'access_token': tok, 'token_type': 'bearer', 'expires_in': 3600, 'expires_at': exp,
            'refresh_token': 'r.' + u['id'], 'user': u}

def as_role(cur, claims):
    role = (claims or {}).get('role', 'anon')
    cur.execute("select set_config('request.jwt.claims', %s, true)", (json.dumps(claims or {'role': 'anon'}),))
    cur.execute(f'set local role {role}')

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, code, body=b'', ctype='application/json', extra=None):
        if isinstance(body, (dict, list)): body = json.dumps(body).encode()
        elif isinstance(body, str): body = body.encode()
        self.send_response(code)
        self.send_header('Content-Type', ctype)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Headers', '*')
        self.send_header('Access-Control-Allow-Methods', '*')
        self.send_header('Access-Control-Expose-Headers', 'Content-Range, Range')
        for k, v in (extra or {}).items(): self.send_header(k, v)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        if self.command != 'HEAD': self.wfile.write(body)
    def body(self):
        n = int(self.headers.get('Content-Length') or 0)
        return self.rfile.read(n) if n else b''
    def claims(self):
        a = self.headers.get('Authorization', '')
        return verify(a[7:]) if a.startswith('Bearer ') else None
    def do_OPTIONS(self): self.send(204)
    def do_HEAD(self): self.route()
    def do_GET(self): self.route()
    def do_POST(self): self.route()
    def do_PATCH(self): self.route()
    def do_PUT(self): self.route()
    def do_DELETE(self): self.route()

    def route(self):
        u = urlparse(self.path); p = u.path
        try:
            if p.startswith('/rest/v1/'): return self.rest(p[8:], u.query)
            if p.startswith('/auth/v1/'): return self.auth(p[8:], parse_qs(u.query))
            if p.startswith('/storage/v1/'): return self.storage(p[11:], parse_qs(u.query))
            return self.static(p)
        except Exception as e:
            import traceback; traceback.print_exc()
            return self.send(500, {'message': str(e)})

    def rest(self, path, query):
        import re
        from psycopg2.extras import Json
        IDENT = re.compile(r'^[a-z_][a-z0-9_]*$')
        def ident(x):
            if not IDENT.match(x): raise ValueError('bad identifier ' + x)
            return '"' + x + '"'
        claims = self.claims() or {'role': 'anon'}
        qs = parse_qs(query, keep_blank_values=True)
        accept = self.headers.get('Accept', '')
        single = 'vnd.pgrst.object' in accept
        prefer = self.headers.get('Prefer', '')
        con = db(); cur = con.cursor()
        def err(e):
            msg = (getattr(e, 'pgerror', None) or str(e)).strip().split('\n')[0].replace('ERROR:  ', '')
            code = getattr(e, 'pgcode', None) or 'PGRST000'
            st = 403 if code == '42501' else 400
            return self.send(st, {'code': code, 'message': msg, 'details': None, 'hint': None})
        def vals(v):
            if v.startswith('(') and v.endswith(')'):
                return [x.strip().strip('"') for x in v[1:-1].split(',')]
            return v
        def cond(col, expr, params):
            neg = False
            if expr.startswith('not.'): neg = True; expr = expr[4:]
            op, _, v = expr.partition('.')
            c = ident(col)
            if op == 'is':
                sql = f'{c} is ' + {'null': 'null', 'true': 'true', 'false': 'false'}[v]
            elif op == 'in':
                params.append(tuple(vals(v))); sql = f'{c} in %s'
            elif op in ('like', 'ilike'):
                params.append(v.replace('*', '%')); sql = f'{c} {op} %s'
            elif op == 'cs':
                params.append(vals(v.replace('{', '(').replace('}', ')'))); sql = f'{c} @> %s'
            else:
                o = {'eq': '=', 'neq': '<>', 'gt': '>', 'gte': '>=', 'lt': '<', 'lte': '<='}[op]
                params.append(v); sql = f'{c} {o} %s'
            return f'not ({sql})' if neg else sql
        def where(params):
            parts = []
            for k, vs in qs.items():
                if k in ('select', 'order', 'limit', 'offset', 'on_conflict', 'columns'): continue
                for v in vs:
                    if k == 'or':
                        sub = []
                        for item in v.strip('()').split(','):
                            col, _, ex = item.partition('.')
                            sub.append(cond(col, ex, params))
                        parts.append('(' + ' or '.join(sub) + ')')
                    else:
                        parts.append(cond(k, v, params))
            return (' where ' + ' and '.join(parts)) if parts else ''
        def cols():
            sel = qs.get('select', ['*'])[0]
            if sel in ('*', ''): return '*'
            return ', '.join(ident(c.strip()) for c in sel.split(','))
        try:
            cur.execute('begin'); as_role(cur, claims); cur.execute("select set_config('request.headers', %s, true)", (json.dumps({k.lower(): v for k, v in self.headers.items()}),))
            if path.startswith('/rpc/'):
                fn = path[5:]; ident(fn)
                args = json.loads(self.body() or b'{}') if self.command == 'POST' else {k: v[0] for k, v in qs.items() if k != 'apikey'}
                cur.execute("select t.typtype, p.prorettype = 'void'::regtype, p.proretset from pg_proc p join pg_type t on t.oid = p.prorettype where p.proname = %s and p.pronamespace = 'public'::regnamespace limit 1", (fn,))
                info = cur.fetchone()
                if not info: raise ValueError('function not found ' + fn)
                cur.execute("select unnest(proargnames), format_type(unnest(coalesce(proallargtypes, proargtypes::oid[])), null) from pg_proc where proname = %s and pronamespace = 'public'::regnamespace", (fn,))
                ty = dict(cur.fetchall())
                named = ', '.join(f"{ident(k)} => %s{'::' + ty[k] if ty.get(k, '').endswith('[]') else ''}" for k in args)
                params = [Json(v) if ty.get(k) == 'jsonb' and v is not None else v if isinstance(v, list) and all(not isinstance(x, (dict, list)) for x in v) and v else Json(v) if isinstance(v, (dict, list)) else v for k, v in args.items()]
                if info[1]:
                    cur.execute(f'select public.{fn}({named})', params); cur.execute('commit')
                    return self.send(204)
                if info[2]:   # دالة ترجع جدول: قائمة دايماً، مثل Supabase
                    cur.execute(f"select coalesce(json_agg(t), '[]') from public.{fn}({named}) t", params); row = cur.fetchone(); cur.execute('commit'); return self.send(200, json.dumps(row[0]))
                if info[0] == 'c':
                    cur.execute(f'select row_to_json(t) from public.{fn}({named}) t', params)
                else:
                    cur.execute(f'select to_json(public.{fn}({named}))', params)
                row = cur.fetchone(); cur.execute('commit')
                return self.send(200, json.dumps(row[0] if row else None))
            table = ident(path.strip('/'))
            params = []
            if self.command in ('GET', 'HEAD'):
                w = where(params)
                order = ''
                if 'order' in qs:
                    obs = []
                    for o in qs['order'][0].split(','):
                        bits = o.split('.'); c = ident(bits[0])
                        d = ' desc' if 'desc' in bits[1:] else ' asc'
                        n = ' nulls last' if 'nullslast' in bits else (' nulls first' if 'nullsfirst' in bits else '')
                        obs.append(c + d + n)
                    order = ' order by ' + ', '.join(obs)
                lim = ''
                rng = self.headers.get('Range')
                if 'limit' in qs: lim = f" limit {int(qs['limit'][0])}"
                if 'offset' in qs: lim += f" offset {int(qs['offset'][0])}"
                if rng and not lim:
                    a, b = rng.split('-'); lim = f' limit {int(b) - int(a) + 1} offset {int(a)}'
                cur.execute(f'select coalesce(json_agg(t), \'[]\'::json) from (select {cols()} from public.{table}{w}{order}{lim}) t', params)
                rows = cur.fetchone()[0]
                extra = {}
                if 'count=exact' in prefer:
                    cur.execute(f'select count(*) from public.{table}{w}', params)
                    total = cur.fetchone()[0]
                    extra['Content-Range'] = f'0-{max(len(rows) - 1, 0)}/{total}' if rows else f'*/{total}'
                cur.execute('commit')
                if single:
                    if len(rows) != 1:
                        return self.send(406, {'code': 'PGRST116', 'details': f'The result contains {len(rows)} rows', 'hint': None, 'message': 'JSON object requested, multiple (or no) rows returned'})
                    return self.send(200, json.dumps(rows[0]), 'application/json', extra)
                return self.send(200, json.dumps(rows), 'application/json', extra)
            ret = 'return=representation' in prefer
            if self.command == 'POST':
                body = json.loads(self.body() or b'[]')
                items = body if isinstance(body, list) else [body]
                out = []
                for it in items:
                    ks = list(it.keys())
                    vs = [Json(v) if isinstance(v, dict) or (isinstance(v, list) and v and isinstance(v[0], dict)) else v for v in it.values()]
                    sql = f"insert into public.{table} ({', '.join(ident(k) for k in ks)}) values ({', '.join(['%s'] * len(ks))})"
                    if 'merge-duplicates' in prefer:
                        cur.execute("select a.attname from pg_index i join pg_attribute a on a.attrelid=i.indrelid and a.attnum=any(i.indkey) where i.indrelid=('public.'||%s)::regclass and i.indisprimary", (path.strip('/'),))
                        pk = [r[0] for r in cur.fetchall()]
                        conf = qs.get('on_conflict', [','.join(pk)])[0].split(',')
                        upd = [k for k in ks if k not in conf]
                        sql += f" on conflict ({', '.join(ident(c) for c in conf)}) do " + (('update set ' + ', '.join(f'{ident(k)} = excluded.{ident(k)}' for k in upd)) if upd else 'nothing')
                    if ret: sql = f'with ins as ({sql} returning *) select row_to_json(x) from (select {cols()} from ins) x'
                    cur.execute(sql, vs)
                    if ret: out.append(cur.fetchone()[0])
                cur.execute('commit')
                if not ret: return self.send(201, b'')
                if single: return self.send(201, json.dumps(out[0]))
                return self.send(201, json.dumps(out))
            if self.command == 'PATCH':
                body = json.loads(self.body() or b'{}')
                sets = ', '.join(f'{ident(k)} = %s' for k in body)
                vs = [Json(v) if isinstance(v, dict) or (isinstance(v, list) and v and isinstance(v[0], dict)) else v for v in body.values()]
                w = where(params)
                sql = f'update public.{table} set {sets}{w}'
                if ret: sql = f'with up as ({sql} returning *) select coalesce(json_agg(x), \'[]\'::json) from (select {cols()} from up) x'
                cur.execute(sql, vs + params)
                out = cur.fetchone()[0] if ret else None
                cur.execute('commit')
                if not ret: return self.send(204)
                if single:
                    if len(out) != 1: return self.send(406, {'code': 'PGRST116', 'message': 'JSON object requested, multiple (or no) rows returned', 'details': None, 'hint': None})
                    return self.send(200, json.dumps(out[0]))
                return self.send(200, json.dumps(out))
            if self.command == 'DELETE':
                w = where(params)
                cur.execute(f'delete from public.{table}{w}', params)
                cur.execute('commit')
                return self.send(204)
            return self.send(405, {'message': 'method'})
        except Exception as e:
            try: cur.execute('rollback')
            except Exception: pass
            return err(e)

    def auth(self, path, q):
        b = self.body(); j = json.loads(b) if b else {}
        con = db(); cur = con.cursor()
        sel = 'select id, email, raw_user_meta_data, email_confirmed_at, created_at from auth.users'
        if path == '/signup':
            email = j['email'].strip().lower()
            cur.execute(sel + ' where email=%s', (email,))
            row0 = cur.fetchone()
            if row0 and not AUTOCONFIRM: return self.send(200, {**user_json(row0), 'id': '00000000-0000-0000-0000-000000000000', 'identities': []})
            if row0: return self.send(422, {'code': 'user_already_exists', 'msg': 'User already registered', 'message': 'User already registered'})
            cur.execute('insert into auth.users(email, encrypted_password, raw_user_meta_data, email_confirmed_at) values (%s,%s,%s,%s) returning id, email, raw_user_meta_data, email_confirmed_at, created_at',
                        (email, pwhash(j['password']), json.dumps(j.get('data') or {}), time.strftime('%Y-%m-%d %H:%M:%S') if AUTOCONFIRM else None))
            row = cur.fetchone()
            return self.send(200, session_for(row) if AUTOCONFIRM else {**user_json(row), 'identities': [{'id': '1'}]})
        if path == '/token':
            gt = q.get('grant_type', [''])[0]
            if gt == 'password':
                cur.execute(sel + ' where email=%s and encrypted_password=%s', (j['email'].strip().lower(), pwhash(j['password'])))
                row = cur.fetchone()
                if not row: return self.send(400, {'error': 'invalid_grant', 'error_description': 'Invalid login credentials', 'msg': 'Invalid login credentials', 'code': 'invalid_credentials'})
                if not row[3]: return self.send(400, {'error': 'invalid_grant', 'error_description': 'Email not confirmed', 'msg': 'Email not confirmed', 'code': 'email_not_confirmed'})
                cur.execute('update auth.users set last_sign_in_at=now() where id=%s', (row[0],))
                return self.send(200, session_for(row))
            if gt == 'refresh_token':
                uid = j.get('refresh_token', '')[2:]
                cur.execute(sel + ' where id=%s', (uid,)); row = cur.fetchone()
                return self.send(200, session_for(row)) if row else self.send(400, {'error': 'invalid_grant'})
        if path == '/user':
            c = self.claims()
            if not c or c.get('role') != 'authenticated': return self.send(401, {'msg': 'invalid token'})
            if self.command == 'PUT':
                if j.get('password'): cur.execute('update auth.users set encrypted_password=%s where id=%s', (pwhash(j['password']), c['sub']))
                if isinstance(j.get('data'), dict): cur.execute('update auth.users set raw_user_meta_data=coalesce(raw_user_meta_data,\'{}\'::jsonb)||%s::jsonb where id=%s', (json.dumps(j['data']), c['sub']))
                if j.get('email') == 'taken@t.ae': return self.send(422, {'code': 'email_exists', 'msg': 'A user with this email address has already been registered'})
            cur.execute(sel + ' where id=%s', (c['sub'],)); row = cur.fetchone()
            return self.send(200, {**user_json(row), 'factors': factors(row[0])})
        if path.startswith('/factors'):
            c = self.claims(); uid = c['sub']; seg = path.strip('/').split('/')
            if len(seg) == 1:
                cur.execute('insert into auth.mfa_factors(user_id, friendly_name) values (%s,%s) returning id', (uid, j.get('friendly_name')))
                return self.send(200, {'id': str(cur.fetchone()[0]), 'type': 'totp', 'friendly_name': j.get('friendly_name'), 'totp': {'qr_code': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9"><path d="M0 0h9v9H0z"/></svg>', 'secret': 'ABCD', 'uri': 'otpauth://x'}})
            if self.command == 'DELETE':
                cur.execute("select status from auth.mfa_factors where id=%s", (seg[1],)); s = cur.fetchone()
                if s and s[0] == 'verified' and c.get('aal') != 'aal2': return self.send(422, {'code': 'insufficient_aal', 'msg': 'AAL2 required'})
                cur.execute('delete from auth.mfa_factors where id=%s and user_id=%s', (seg[1], uid)); return self.send(200, {'id': seg[1]})
            if seg[2] == 'challenge': return self.send(200, {'id': 'ch', 'type': 'totp', 'expires_at': int(time.time()) + 300})
            if j.get('code') != '123456': return self.send(422, {'code': 'mfa_verification_failed', 'msg': 'Invalid TOTP code entered'})
            cur.execute("update auth.mfa_factors set status='verified' where id=%s and user_id=%s", (seg[1], uid)); cur.execute(sel + ' where id=%s', (uid,))
            return self.send(200, session_for(cur.fetchone(), 'aal2'))
        if path in ('/logout', '/recover', '/resend', '/otp'): return self.send(200, {})
        if path == '/verify':
            cur.execute('update auth.users set email_confirmed_at=now() where id::text=%s returning id, email, raw_user_meta_data, email_confirmed_at, created_at', (j.get('token_hash'),)); row = cur.fetchone()
            return self.send(200, session_for(row)) if row else self.send(403, {'code': 'otp_expired', 'msg': 'Email link is invalid or has expired'})
        return self.send(404, {'msg': 'not mocked ' + path})

    def storage(self, path, q):
        parts = path.strip('/').split('/')
        con = db(); cur = con.cursor()
        c = self.claims() or {'role': 'anon'}
        if parts[0] == 'object' and len(parts) > 1 and parts[1] == 'public':
            bucket, name = parts[2], unquote('/'.join(parts[3:]))
            f = os.path.join(FILES, bucket, name)
            if not os.path.exists(f): return self.send(404, {'message': 'not found'})
            return self.send(200, open(f, 'rb').read(), mimetypes.guess_type(f)[0] or 'application/octet-stream', {'Cache-Control': 'public, max-age=31536000'})
        if parts[0] == 'object' and len(parts) > 1 and parts[1] == 'sign':
            bucket, name = parts[2], unquote('/'.join(parts[3:]))
            if self.command == 'POST':
                cur.execute('begin'); as_role(cur, c)
                cur.execute('select 1 from storage.objects where bucket_id=%s and name=%s', (bucket, name)); ok = cur.fetchone()
                cur.execute('rollback')
                if not ok: return self.send(400, {'statusCode': '404', 'error': 'not_found', 'message': 'Object not found'})
                tok = jwt({'b': bucket, 'n': name, 'exp': int(time.time()) + 600})
                return self.send(200, {'signedURL': f'/object/sign/{bucket}/{name}?token={tok}'})
            tok = verify(q.get('token', [''])[0])
            if not tok: return self.send(400, {'message': 'bad token'})
            f = os.path.join(FILES, bucket, name)
            return self.send(200, open(f, 'rb').read(), mimetypes.guess_type(f)[0] or 'application/octet-stream')
        if parts[0] == 'object' and self.command in ('POST', 'PUT'):
            bucket, name = parts[1], unquote('/'.join(parts[2:]))
            data = self.body()
            ctype = self.headers.get('Content-Type', '')
            if ctype.startswith('multipart/form-data'):
                import email
                msg = email.message_from_bytes(b'Content-Type: ' + ctype.encode() + b'\r\n\r\n' + data)
                for part in msg.get_payload():
                    if part.get_filename() is not None or part.get_content_type() not in ('text/plain',):
                        data = part.get_payload(decode=True); ctype = part.get_content_type(); break
            cur.execute('begin'); as_role(cur, c)
            try:
                cur.execute('insert into storage.objects(bucket_id, name, owner, metadata) values (%s,%s,%s,%s)' + (' on conflict (bucket_id, name) do update set metadata = excluded.metadata' if self.headers.get('x-upsert') == 'true' else ''),
                            (bucket, name, c.get('sub'), json.dumps({'size': len(data), 'mimetype': ctype})))
                cur.execute('select file_size_limit, allowed_mime_types from storage.buckets where id=%s', (bucket,))
                lim, mimes = cur.fetchone() or (None, None)
                if lim and len(data) > lim: raise Exception('Payload too large')
                if mimes and ctype not in mimes: raise Exception('mime type not allowed ' + ctype)
                cur.execute('commit')
            except Exception as e:
                cur.execute('rollback')
                return self.send(403 if 'security' in str(e) else 400, {'statusCode': '403', 'error': 'Unauthorized', 'message': str(e)})
            f = os.path.join(FILES, bucket, name); os.makedirs(os.path.dirname(f), exist_ok=True)
            open(f, 'wb').write(data)
            return self.send(200, {'Key': f'{bucket}/{name}', 'Id': str(uuid.uuid4())})
        if parts[0] == 'object' and self.command == 'DELETE':
            bucket = parts[1]; j = json.loads(self.body() or b'{}')
            out = []
            cur.execute('begin'); as_role(cur, c)
            for name in j.get('prefixes', []):
                cur.execute('delete from storage.objects where bucket_id=%s and name=%s returning name', (bucket, name))
                if cur.fetchone():
                    out.append({'name': name}); f = os.path.join(FILES, bucket, name)
                    if os.path.exists(f): os.remove(f)
            cur.execute('commit')
            return self.send(200, out)
        return self.send(404, {'message': 'not mocked'})

    def static(self, p):
        if p.endswith('/') and p != '/': p = p.rstrip('/')
        if p == '/' or p == '': p = '/index.html'
        f0 = os.path.join(SITE, unquote(p.lstrip('/')))
        if not os.path.isfile(f0) and not os.environ.get('NORULES'):
            seg = p.lstrip('/').split('/')
            if seg[0] in ('store', 'product', 'post', 'dashboard', 'admin') and len(seg) > 1: p = '/' + seg[0] + '.html'
            elif len(seg) == 1 and os.path.isfile(os.path.join(SITE, seg[0] + '.html')): p = '/' + seg[0] + '.html'
        f = os.path.normpath(os.path.join(SITE, unquote(p.lstrip('/'))))
        if not f.startswith(os.path.abspath(SITE)) or not os.path.isfile(f):
            f404 = os.path.join(SITE, '404.html')
            return self.send(404, open(f404, 'rb').read() if os.path.exists(f404) else b'not found', 'text/html')
        ctype = mimetypes.guess_type(f)[0] or 'application/octet-stream'
        if f.endswith('.js'): ctype = 'text/javascript'
        return self.send(200, open(f, 'rb').read(), ctype + ('; charset=utf-8' if ctype.startswith('text') else ''))

if __name__ == '__main__':
    print('ANON', ANON, flush=True)
    ThreadingHTTPServer(('127.0.0.1', PORT), H).serve_forever()
