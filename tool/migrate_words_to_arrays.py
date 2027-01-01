"""One-time move of deck words onto each deck's own document.

Before: categories/{id}/words/{wordId} {word: "..."}  (one read per word)
After:  categories/{id}.words = ["...", ...]          (one read per deck)
        metadata/version.decks = {id: {name, icon, lastUpdated}}
        metadata/version.decksComplete = true  (the app trusts the list now)

The words subcollections are left in place so app versions up to 1.1.4 keep
working. lastUpdated is NOT changed, so phones don't re-download every deck.

Needs the Firebase CLI to be logged in (run `firebase projects:list` first to
refresh its token). Writes a backup of every deck before changing anything.

    python tool/migrate_words_to_arrays.py --dry   # read and report only
    python tool/migrate_words_to_arrays.py         # do it
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request

PROJECT = 'heads-up-2ecfd'
ROOT = f'projects/{PROJECT}/databases/(default)/documents'
API = 'https://firestore.googleapis.com/v1/'
DRY = '--dry' in sys.argv
BACKUP = os.path.expanduser(
    '~/Documents/Guess It online decks backup before word lists.json')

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


decks = list_all('/categories')
print(f'{len(decks)} decks')
snapshot, plan = {}, []
for deck in decks:
    cid = deck['name'].rsplit('/', 1)[1]
    name = deck['fields'].get('name', {}).get('stringValue', cid)
    words = [d['fields']['word']['stringValue']
             for d in list_all(f'/categories/{cid}/words')
             if d.get('fields', {}).get('word', {}).get('stringValue', '').strip()]
    existing = deck['fields'].get('words', {}).get('arrayValue', {}).get('values')
    last = int(deck['fields'].get('lastUpdated', {}).get('integerValue', 0))
    snapshot[name] = {'id': cid, 'lastUpdated': last,
                      'icon': deck['fields'].get('icon', {}).get('stringValue'),
                      'words': words}
    plan.append((cid, name, words, existing is not None))
    print(f'  {name}: {len(words)} words' + ('  (already has a list)' if existing is not None else ''))

json.dump(snapshot, open(BACKUP, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print('backup:', BACKUP)
print('total words:', sum(len(p[2]) for p in plan))
if DRY:
    sys.exit()

for cid, name, words, _ in plan:
    call('PATCH', API + ROOT + f'/categories/{cid}?updateMask.fieldPaths=words',
         {'fields': {'words': {'arrayValue': {
             'values': [{'stringValue': w} for w in words]}}}})

# The deck list phones read in one go. timestamp is left alone so phones
# don't think every deck changed.
index = {cid: {'mapValue': {'fields': {
    'name': {'stringValue': name},
    'icon': {'stringValue': snapshot[name]['icon'] or 'category'},
    'lastUpdated': {'integerValue': str(snapshot[name]['lastUpdated'])},
}}} for cid, name, _, _ in plan}
call('PATCH', API + ROOT + '/metadata/version'
     '?updateMask.fieldPaths=decks&updateMask.fieldPaths=decksComplete',
     {'fields': {'decks': {'mapValue': {'fields': index}},
                 'decksComplete': {'booleanValue': True}}})

# Check: each deck's list matches its subcollection.
bad = 0
for deck in list_all('/categories'):
    cid = deck['name'].rsplit('/', 1)[1]
    got = [v['stringValue'] for v in
           deck['fields'].get('words', {}).get('arrayValue', {}).get('values', [])]
    want = next(p[2] for p in plan if p[0] == cid)
    if got != want:
        bad += 1
        print('MISMATCH', cid, len(got), len(want))
v = call('GET', API + ROOT + '/metadata/version')['fields']
n = len(v['decks']['mapValue'].get('fields', {}))
print(f'deck list: {n} decks, complete={v["decksComplete"]["booleanValue"]}')
if n != len(plan):
    bad += 1
print('done' if not bad else f'{bad} problems')
