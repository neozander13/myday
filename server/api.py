"""Private single-account snapshot store. Nginx terminates TLS."""
import hmac
import json
import os
import sqlite3
from pathlib import Path
from wsgiref.simple_server import make_server, WSGIRequestHandler

keys = Path('/etc/myday/keys').read_text().splitlines()
assert keys and all(len(k)>=24 for k in keys)
db = sqlite3.connect('history.sqlite')
db.execute("CREATE TABLE IF NOT EXISTS versions(id INTEGER PRIMARY KEY, ts INTEGER, data TEXT NOT NULL)")

def app(env, start):
    def reply(status, obj):
        start(status, [('Content-Type','application/json'),('Cache-Control','no-store')])
        return [json.dumps(obj,ensure_ascii=False).encode()]
    auth=env.get('HTTP_AUTHORIZATION','').encode()
    if not any(hmac.compare_digest(auth, ('Bearer '+k).encode()) for k in keys):
        return reply('401 Unauthorized',{})
    if env['PATH_INFO']!='/v1/sync' or env['REQUEST_METHOD']!='POST':
        return reply('404 Not Found',{})
    try:
        n=int(env.get('CONTENT_LENGTH') or 0)
        if not 0<n<=8388608: raise ValueError()
        msg=json.loads(env['wsgi.input'].read(n))
        rev=msg['rev']
        if type(rev)!=int: raise ValueError()
        data=msg.get('data')
        if data is not None:
            if set(data)!=set(['tasks','lists']) or not all(isinstance(v,dict) for v in data.values()):
                raise ValueError()
            for group in data.values():
                for ident,row in group.items():
                    if len(ident)!=32 or not isinstance(row.get('name'),str): raise ValueError()
            for row in data['tasks'].values():
                if row['list_id'] is not None and row['list_id'] not in data['lists']: raise ValueError()
                if not isinstance(json.loads(row['steps']),list): raise ValueError()
    except (ValueError,TypeError,KeyError,AttributeError,RecursionError):
        return reply('400 Bad Request',{})
    with db:
        db.execute('BEGIN IMMEDIATE')
        top=db.execute('SELECT coalesce(max(id),0) FROM versions').fetchone()[0]
        if rev!=top:
            current=json.loads(db.execute('SELECT data FROM versions WHERE id=?',(top,)).fetchone()[0]) if top else dict(tasks={},lists={})
            return reply('200 OK',dict(rev=top,data=current))
        if data is not None:
            top=db.execute('INSERT INTO versions(ts,data) VALUES(unixepoch(),?)',(json.dumps(data,ensure_ascii=False),)).lastrowid
            db.execute('DELETE FROM versions WHERE id<=?',(top-100,))
    return reply('200 OK',dict(rev=top))

if __name__=='__main__':
    make_server('127.0.0.1',8765,app).serve_forever()
