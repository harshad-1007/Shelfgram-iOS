# Shelfgram for iPhone

An unofficial app built on [Telegram for iOS](https://github.com/TelegramMessenger/Telegram-iOS). Not made or endorsed by Telegram.

The build takes Telegram's source at the commit in `upstream.txt` and applies the changes in `scripts/prepare.py`;
the black, white and orange look is in `scripts/look.py` and `look/`.
Run it from **Actions > Build Shelfgram for iPhone**. It needs one repository secret, `TELEGRAM_API_ID`.
Or build on [codemagic.io](https://codemagic.io) with `codemagic.yaml`; it needs `TELEGRAM_API_ID` in a variable group named `telegram`.

The built file holds a placeholder instead of the API hash, so it cannot log in as it is. Put your own hash from
https://my.telegram.org/apps in with `python scripts/insert_key.py built.ipa Shelfgram.ipa local.properties`, then sign and install it.
Never commit the hash or share the finished file.

Telegram's source is licensed under the GNU GPL; the changes here are under the same licence.
