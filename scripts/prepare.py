"""Turns a checkout of Telegram-iOS (path given as argument) into Shelfgram. Stops if the source is not as expected."""
import json, os, re, shutil, sys
from pathlib import Path
import look, features, names, people
SRC, HERE = Path(sys.argv[1]), Path(__file__).resolve().parent.parent
BUNDLE, TEAM = 'com.shelfgram.app', 'SHELFGRAM0'      # Sideloadly replaces both when it signs
PLACEHOLDER_HASH = '5be1f6a000000000000000005be1f6a0'  # the real API hash is put in after the build, off GitHub

def edit(name, *pairs):
    p = SRC / name; t = p.read_bytes().decode('utf-8')
    for old, new in pairs:
        if t.count(old) != 1: sys.exit(f'{name}: expected one match, found {t.count(old)}: {old[:70]!r}')
        t = t.replace(old, new)
    p.write_bytes(t.encode('utf-8'))

edit('Telegram/BUILD', ('<key>CFBundleDisplayName</key>\n    <string>Telegram</string>\n    """\n)\n\nplist_fragment(\n    name = "MtProtoKitInfoPlist"',
                        '<key>CFBundleDisplayName</key>\n    <string>Shelfgram</string>\n    """\n)\n\nplist_fragment(\n    name = "MtProtoKitInfoPlist"'),
    ('    <key>CFBundleDisplayName</key>\n    <string>Telegram</string>\n    <key>CFBundleIdentifier</key>\n    <string>{telegram_bundle_id}</string>\n    <key>CFBundleName</key>\n    <string>Telegram</string>\n    <key>CFBundlePackageType</key>',
     '    <key>CFBundleDisplayName</key>\n    <string>Shelfgram</string>\n    <key>CFBundleIdentifier</key>\n    <string>{telegram_bundle_id}</string>\n    <key>CFBundleName</key>\n    <string>Shelfgram</string>\n    <key>CFBundlePackageType</key>'))
# A re-signed app may not get the shared container; Telegram then stops with "Error 2". Use the app's own folder instead.
edit('submodules/TelegramUI/Sources/AppDelegate.swift', (
    'let maybeAppGroupUrl = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupName)\n',
    'let maybeAppGroupUrl: URL? = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupName) ?? (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))\n'))
# No debug symbols: they need more disk space than the build machine has to spare.
edit('build-system/Make/Make.py', (
    "                # Generate DSYM files when building.\n                '--apple_generate_dsym',\n\n                # Require DSYM files as build output.\n                '--output_groups=+dsyms',\n            ] + self.common_release_args", 
    "            ] + self.common_release_args"))
with open(SRC / '.bazelrc', 'a', newline='\n') as f:
    f.write('\n# Shelfgram: no extensions (a free Apple ID allows few app IDs)\nbuild --//Telegram:disableExtensions\n')

icon = SRC / 'Telegram/Telegram-iOS/Telegram.icon'
shutil.rmtree(icon / 'Assets'); (icon / 'Assets').mkdir()
shutil.copy(HERE / 'branding/icon-1024.png', icon / 'Assets/Shelfgram.png')
(icon / 'icon.json').write_text(json.dumps({
    'fill': {'solid': 'srgb:0.02353,0.02353,0.03529,1.00000'},
    'groups': [{'layers': [{'glass': False, 'image-name': 'Shelfgram.png', 'name': 'Shelfgram'}],
                'shadow': {'kind': 'none', 'opacity': 0.5}, 'translucency': {'enabled': False, 'value': 0.5}}],
    'supported-platforms': {'circles': ['watchOS'], 'squares': 'shared'}}, indent=2))

# The other app icons are ours too, one for each colour of Shelfgram Premium and one without
icons = ['ShelfOcean', 'ShelfViolet', 'ShelfEmerald', 'ShelfRose', 'ShelfMono']
edit('Telegram/BUILD', ('"BlackIcon",\n    "BlackClassicIcon",\n    "BlackFilledIcon",\n    "BlueIcon",\n    "BlueClassicIcon",\n    "BlueFilledIcon",\n    "WhiteFilledIcon",\n    "New1",\n    "New2",\n    "Premium",\n    "PremiumBlack",\n    "PremiumTurbo",\n',
                        ''.join(f'"{name}",\n    ' for name in icons).rstrip(' ')))
for name in icons:
    folder = SRC / f'Telegram/Telegram-iOS/{name}.alticon'
    folder.mkdir(exist_ok=True)
    for size in ('@2x', '@3x'): shutil.copy(HERE / f'branding/icons/{name}{size}.png', folder / f'{name}{size}.png')

api_id = os.environ['TELEGRAM_API_ID'].strip()
if not re.fullmatch(r'\d+', api_id): sys.exit('TELEGRAM_API_ID must be a number')
(SRC / 'build-system/shelfgram.json').write_text(json.dumps({
    'bundle_id': BUNDLE, 'api_id': api_id, 'api_hash': PLACEHOLDER_HASH, 'team_id': TEAM, 'is_internal_build': 'false',
    'is_appstore_build': 'false', 'appstore_id': '0', 'app_specific_url_scheme': 'tg', 'premium_iap_product_id': '',
    'enable_siri': False, 'enable_icloud': False}))
look.apply(SRC, HERE, edit)
features.apply(SRC, HERE, edit)
names.apply(SRC, HERE, edit)
people.apply(SRC, HERE, edit)
print('Shelfgram source ready')
