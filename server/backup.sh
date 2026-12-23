#!/bin/sh
set -eu
umask 077
mkdir -p /var/backups/myday
python3 - <<'PY'
import sqlite3,datetime,pathlib
root=pathlib.Path('/var/backups/myday')
src=sqlite3.connect('file:/var/lib/myday/history.sqlite?mode=ro',uri=True)
dst=sqlite3.connect(root / (datetime.date.today().isoformat()+'.db'))
src.backup(dst)
assert dst.execute('pragma integrity_check').fetchone()==('ok',)
dst.close()
for f in sorted(root.glob('????-??-??.db'))[:-7]:
    f.unlink()
PY
