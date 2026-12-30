"""Usage: insert_key.py built.ipa result.ipa local.properties - puts the real API hash into a built IPA. Run it on your own computer."""
import re, sys, zipfile
OLD = b'5be1f6a000000000000000005be1f6a0'
src, dst, props = sys.argv[1:]
m = re.search(r'^TELEGRAM_API_HASH=([0-9a-f]{32})\s*$', open(props, encoding='utf-8').read(), re.M)
if not m: sys.exit('TELEGRAM_API_HASH not found')
new, hits = m[1].encode(), 0
with zipfile.ZipFile(src) as a, zipfile.ZipFile(dst, 'w', zipfile.ZIP_DEFLATED) as b:
    for i in a.infolist():
        d = a.read(i); n = d.count(OLD); hits += n
        if n: print('key placed in', i.filename)
        b.writestr(i, d.replace(OLD, new), zipfile.ZIP_DEFLATED)
if not hits: sys.exit('The placeholder was not found: this IPA would not be able to log in')
