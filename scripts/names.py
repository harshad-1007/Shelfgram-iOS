"""The app's own name where Telegram's texts speak of the app, and its own welcome picture. Called by prepare.py."""
import re, shutil

DATA = 'submodules/TelegramPresentationData/'


def apply(src, here, edit):
    shutil.copy(here / 'look/ShelfgramNames.swift', src / DATA / 'Sources/ShelfgramNames.swift')
    edit(DATA + 'Sources/PresentationData.swift', ('''                dict["\\(key)_any"] = other
        }
    }
    return dict
}
''', '''                dict["\\(key)_any"] = other
        }
    }
    return shelfgramNames(dict)
}
'''))
    edit(DATA + 'Sources/DefaultPresentationStrings.swift',
         ('dict: NSDictionary(contentsOf:', 'dict: shelfgramNames(NSDictionary(contentsOf:'),
         ('forLocalization: "en")!)) as! [String : String]), secondaryComponent', 'forLocalization: "en")!)) as! [String : String])), secondaryComponent'))

    # the questions of the iPhone itself, in every language
    english = 'Telegram/Telegram-iOS/en.lproj/InfoPlist.strings'
    edit(english, ('Telegram will continuously upload your contacts to its heavily encrypted cloud servers to let', 'Shelfgram will continuously upload your contacts to the heavily encrypted cloud servers of Telegram to let'))
    edit('Telegram/BUILD', ('<string>Telegram stores your contacts heavily encrypted in the cloud to let', '<string>Shelfgram stores your contacts heavily encrypted in the cloud of Telegram to let'))
    changed = 0
    for path in sorted((src / 'Telegram/Telegram-iOS').glob('*.lproj/*')):
        if path.name in ('InfoPlist.strings', 'AppIntentVocabulary.plist'):
            data = new = path.read_bytes()
            for encoding in ('utf-8', 'utf-16-le', 'utf-16-be'):
                new = re.sub(re.escape('Telegram'.encode(encoding)) + b'(?!' + ' to let'.encode(encoding) + b')', 'Shelfgram'.encode(encoding), new)
            if new != data:
                path.write_bytes(new)
                changed += 1
    assert changed > 0
    build = (src / 'Telegram/BUILD').read_text(encoding='utf-8')
    build, count = re.subn(r'(UsageDescription</key>\n\s*<string>[^<]*?)Telegram(?! to let)', r'\1Shelfgram', build)
    assert count >= 3, count
    (src / 'Telegram/BUILD').write_bytes(build.encode('utf-8'))

    # the title over the chats
    v2 = 'submodules/TelegramUI/Components/ChatList/ChatListV2Screen/Sources/'
    edit(v2 + 'ChatListV2HeaderHost.swift', ('            title = strings.DialogList_Title\n', '            title = "Shelfgram"\n'))
    for name in (v2 + 'ChatListV2HeaderModel.swift', 'submodules/ChatListUI/Sources/ChatListController.swift'):
        edit(name, ('                defaultTitle = presentationData.strings.DialogList_Title\n', '                defaultTitle = "Shelfgram"\n'))

    # welcome page: the logo instead of the paper plane
    for folder in ('Telegram/Telegram-iOS/Resources/intro', 'submodules/RMIntro/Sources/platform/ios/Resources'):
        (src / folder).mkdir(parents=True, exist_ok=True)
        shutil.copy(here / 'branding/intro-logo.png', src / folder / 'telegram_sphere@2x.png')
        shutil.copy(here / 'branding/intro-empty.png', src / folder / 'telegram_plane1@2x.png')

    # Telegram's other icons are not ours to use
    path = src / 'submodules/TelegramUI/Sources/AppDelegate.swift'
    text = path.read_bytes().decode('utf-8')
    start = text.index('        }, getAvailableAlternateIcons: {\n') + len('        }, getAvailableAlternateIcons: {\n')
    end = text.index('        }, getAlternateIconName: {\n', start)
    path.write_bytes((text[:start] + '            return []\n' + text[end:]).encode('utf-8'))
