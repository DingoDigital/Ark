#!/usr/bin/env python3
"""Summary of a .jwlibrary backup's structure. Never prints note text, titles or names.

    python3 -I tool/inspect_backup.py path/to/backup.jwlibrary

Shows: manifest fields (device name hidden), whether the hash matches, schema
version, every table with its row count, and the value spreads that matter
for merging. Use it on each new JW Library version and compare with
docs/FORMAT.md. Run it outside the repo's folder on real backups; paste only
what you'd be happy to make public.
"""
import hashlib
import json
import sqlite3
import sys
import tempfile
import zipfile


def main(path):
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        manifest = json.loads(z.read('manifest.json'))
        info = manifest.get('userDataBackup', {})
        db_bytes = z.read(info.get('databaseName', 'userData.db'))
    print('files in zip:', len(names), sorted({n.rsplit('.', 1)[-1] if '.' in n else '(none)' for n in names}))
    shown = {k: v for k, v in manifest.items() if k not in ('name', 'userDataBackup')}
    shown['userDataBackup'] = {k: v for k, v in info.items() if k not in ('deviceName', 'hash')}
    print('manifest:', json.dumps(shown))
    print('hash matches:', hashlib.sha256(db_bytes).hexdigest() == info.get('hash'))
    with tempfile.NamedTemporaryFile(suffix='.db') as f:
        f.write(db_bytes)
        f.flush()
        db = sqlite3.connect(f'file:{f.name}?mode=ro', uri=True)
        q = lambda s: db.execute(s).fetchall()
        print('user_version:', q('pragma user_version')[0][0])
        for (t,) in q("select name from sqlite_master where type='table' order by name"):
            print(f'  {t}: {q(f"select count(*) from \"{t}\"")[0][0]} rows')
        print('triggers:', q("select count(*) from sqlite_master where type='trigger'")[0][0],
              'indexes:', q("select count(*) from sqlite_master where type='index'")[0][0])
        spreads = {
            'Location.Type': 'select Type, count(*) from Location group by 1',
            'UserMark.ColorIndex': 'select ColorIndex, count(*) from UserMark group by 1',
            'UserMark.StyleIndex': 'select StyleIndex, count(*) from UserMark group by 1',
            'BlockRange.BlockType': 'select BlockType, count(*) from BlockRange group by 1',
            'Note.BlockType': 'select BlockType, count(*) from Note group by 1',
            'Note has highlight / place': 'select UserMarkId is not null, LocationId is not null, count(*) from Note group by 1, 2',
            'Tag.Type': 'select Type, count(*) from Tag group by 1',
            'timestamp endings': "select substr(Created, 20), count(*) from Note group by 1",
        }
        for label, s in spreads.items():
            try:
                print(f'{label}:', q(s))
            except sqlite3.Error as e:
                print(f'{label}: (not in this schema: {e})')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
