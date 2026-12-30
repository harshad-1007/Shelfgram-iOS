"""Makes throwaway signing files for Shelfgram's bundle id from Telegram's own fake ones. They only let the build finish."""
import datetime, plistlib, shutil, subprocess, sys, tempfile
from pathlib import Path
SRC = Path(sys.argv[1]); FAKE, OUT = SRC / 'build-system/fake-codesigning', SRC / 'build-system/shelfgram-codesigning'
run = lambda *a, **k: subprocess.run(a, check=True, stdout=subprocess.PIPE, **k).stdout
def swap(v):
    if isinstance(v, str): return v.replace('ph.telegra.Telegraph', 'com.shelfgram.app').replace('C67CF9S4VU', 'SHELFGRAM0')
    if isinstance(v, list): return [swap(x) for x in v]
    if isinstance(v, dict): return {k: swap(x) for k, x in v.items()}
    return v
shutil.rmtree(OUT, ignore_errors=True); (OUT / 'profiles').mkdir(parents=True); shutil.copytree(FAKE / 'certs', OUT / 'certs')
with tempfile.TemporaryDirectory() as t:
    pem, body = Path(t) / 'c.pem', Path(t) / 'p.plist'
    pem.write_bytes(run('openssl', 'pkcs12', '-in', str(FAKE / 'certs/SelfSigned.p12'), '-passin', 'pass:', '-nodes', '-legacy'))
    p = plistlib.loads(run('openssl', 'smime', '-inform', 'der', '-verify', '-noverify', '-in', str(FAKE / 'profiles/Telegram.mobileprovision')))
    now = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None, microsecond=0)
    p = swap(p); p.pop('DER-Encoded-Profile', None)
    p.update(CreationDate=now - datetime.timedelta(days=1), ExpirationDate=now + datetime.timedelta(days=364), TimeToLive=365) # Telegram's own ran out
    body.write_bytes(plistlib.dumps(p))
    run('openssl', 'smime', '-sign', '-binary', '-nodetach', '-outform', 'der', '-signer', str(pem), '-inkey', str(pem),
        '-in', str(body), '-out', str(OUT / 'profiles/Telegram.mobileprovision'))
print('Signing files ready')
