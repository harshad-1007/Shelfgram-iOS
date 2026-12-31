# Shelfgram for iPhone

An unofficial app built on [Telegram for iOS](https://github.com/TelegramMessenger/Telegram-iOS). Not made or endorsed by Telegram.

The build takes Telegram's source at the commit in `upstream.txt` and applies the changes in `scripts/prepare.py`;
the black, white and orange look is in `scripts/look.py` and `look/`. `scripts/features.py` adds Shelfgram's own features:

- `flicks/`: Flicks, short videos on your own server, with likes, comments, follows, saved Flicks, sharing into chats, and a shop in every profile.
- `lock/`: chat folders locked with Face ID, Touch ID or the passcode.

`scripts/people.py` takes contacts out: the address book is never read, and lists of people show who you chat with.

Run it from **Actions > Build Shelfgram for iPhone**. It needs one repository secret, `TELEGRAM_API_ID`.
Or build on [codemagic.io](https://codemagic.io) with `codemagic.yaml`; it needs `TELEGRAM_API_ID` in a variable group named `telegram`.

The built file holds a placeholder instead of the API hash, so it cannot log in as it is. Put your own hash from
https://my.telegram.org/apps in with `python scripts/insert_key.py built.ipa Shelfgram.ipa local.properties`, then sign and install it.
The same file may name your Flicks server: `REELS_SERVER=http://...` and `REELS_DEV_KEY=...`.
Never commit the hash or that key, and don't share the finished file.

Telegram's source is licensed under the GNU GPL; the changes here are under the same licence.
