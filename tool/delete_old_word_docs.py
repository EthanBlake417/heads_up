"""One-time cleanup of the old one-document-per-word records.

Decks keep their words as a list on the deck document
(categories/{id}.words). The older categories/{id}/words/{wordId}
documents are only read by app versions up to 1.1.4, so this deletes them.

A deck's old records are deleted only when they hold exactly the same words
as its list; any other deck is skipped and reported. Costs one read and one
delete per old record (about 9,600 each), so run it early in the day: the
free plan allows 50,000 reads and 20,000 deletes a day.

Needs the Firebase CLI to be logged in (run `firebase projects:list` first to
refresh its token).

    python tool/delete_old_word_docs.py --dry   # read and report only
    python tool/delete_old_word_docs.py         # do it
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request
from collections import Counter

PROJECT = 'heads-up-2ecfd'
ROOT = f'projects/{PROJECT}/databases/(default)/documents'
API = 'https://firestore.googleapis.com/v1/'
DRY = '--dry' in sys.argv

sys.stdout.reconfigure(encoding='utf-8')
tok = json.load(open(os.path.expanduser(
    '~/.config/configstore/firebase-tools.json')))['tokens']
assert tok['expires_at'] / 1000 > time.time() + 300, \
    'CLI token expired: run `firebase projects:list` and try again'
HEADERS = {'Authorization': 'Bearer ' + tok['access_token'],
           'Content-Type': 'application/json'}


def call(method, url, body=None):
    req = urllib.request.Request(
        url, method=method, headers=HEADERS,
        data=json.dumps(body).encode() if body is not None else None)
    with urllib.request.urlopen(req) as resp:
        return json.loads(resp.read() or b'{}')


def list_all(path):
    docs, page = [], None
    while True:
        url = API + ROOT + path + '?pageSize=300' + (
            '&pageToken=' + urllib.parse.quote(page) if page else '')
        d = call('GET', url)
        docs += d.get('documents', [])
        page = d.get('nextPageToken')
        if not page:
            return docs


to_delete, skipped = [], []
for deck in list_all('/categories'):
    cid = deck['name'].rsplit('/', 1)[1]
    name = deck['fields'].get('name', {}).get('stringValue', cid)
    values = deck['fields'].get('words', {}).get('arrayValue', {})
    if 'values' not in values and 'words' not in deck['fields']:
        skipped.append(f'{name}: no words list')
        continue
    listed = Counter(v.get('stringValue', '') for v in values.get('values', []))
    old = list_all(f'/categories/{cid}/words')
    if not old:
        continue
    old_words = Counter(
        d.get('fields', {}).get('word', {}).get('stringValue', '') for d in old)
    old_words.pop('', None)
    listed.pop('', None)
    if old_words != listed:
        skipped.append(f'{name}: old records differ from the list '
                       f'({sum(old_words.values())} vs {sum(listed.values())})')
        continue
    to_delete += [d['name'] for d in old]
    print(f'  {name}: {len(old)} old records')

print(f'{len(to_delete)} old records to delete')
for s in skipped:
    print('SKIPPED', s)
if DRY:
    sys.exit()

# A commit holds at most 500 writes.
for i in range(0, len(to_delete), 500):
    call('POST', API + ROOT.rsplit('/documents', 1)[0] + '/documents:commit',
         {'writes': [{'delete': n} for n in to_delete[i:i + 500]]})
print('done' if not skipped else f'done, {len(skipped)} decks skipped')
