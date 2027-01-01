import Foundation
import NaturalLanguage
import SwiftSignalKit
import TelegramCore
import AccountContext
import TelegramUIPreferences
import UndoUI

/// Shelfgram: single messages that the person translated with the button beside them. One tap shows the translation in
/// the message's place, the next one the original. It asks for one message at a time, as the message menu's Translate
/// does; the translation of whole chats stays Telegram Premium's. Nothing is stored.
public final class MessageTranslations {
    public static let shared = MessageTranslations()

    public enum State {
        case loading
        case translated(text: String, entities: [MessageTextEntity])
    }

    private struct Key: Hashable {
        let accountPeerId: EnginePeer.Id
        let messageId: EngineMessage.Id
    }

    private struct Entry {
        /// An edited message starts anew.
        let source: String
        /// Empty where no language was made out.
        let language: String
        var isShown = false
        var isLoading = false
        var translatedTo: String?
        var text = ""
        var entities: [MessageTextEntity] = []
    }

    private let lock = NSLock()
    private var entries: [Key: Entry] = [:]
    private var settings = TranslationSettings.defaultSettings
    private var settingsDisposable: Disposable?
    private var followsSettings = false
    private let recognizerLock = NSLock()
    private let recognizer = NLLanguageRecognizer()

    private init() {
    }

    @discardableResult
    private func locked<T>(_ f: () -> T) -> T {
        self.lock.lock()
        defer {
            self.lock.unlock()
        }
        return f()
    }

    /// Whether the button belongs beside this message: it is in another language, or translated already. Any thread.
    public func offers(context: AccountContext, message: EngineRawMessage) -> Bool {
        guard !message.text.isEmpty, message.id.namespace == Namespaces.Message.Cloud, message.id.peerId.namespace != Namespaces.Peer.SecretChat else {
            return false
        }
        self.followSettings(context: context)

        let key = Key(accountPeerId: context.account.peerId, messageId: message.id)
        let language: String
        let (known, settings) = self.locked {
            return (self.entries[key], self.settings)
        }
        if let known, known.source == message.text {
            if known.isShown {
                return true
            }
            language = known.language
        } else {
            language = self.detectLanguage(message: message)
            self.locked {
                if self.entries.count > 4000 {
                    self.entries = self.entries.filter { $0.value.isShown }
                }
                self.entries[key] = Entry(source: message.text, language: language)
            }
        }
        guard settings.showTranslate, !language.isEmpty else {
            return false
        }
        let configuration = TranslationConfiguration.with(appConfiguration: context.currentAppConfiguration.with { $0 })
        if case .disabled = configuration.manual {
            return false
        }
        return language != self.ownLanguage(context: context) && !effectiveIgnoredTranslationLanguages(context: context, ignoredLanguages: settings.ignoredLanguages).contains(language)
    }

    /// What to show in place of the message's text, if anything. Any thread.
    public func state(context: AccountContext, message: EngineRawMessage) -> State? {
        let key = Key(accountPeerId: context.account.peerId, messageId: message.id)
        return self.locked {
            guard let entry = self.entries[key], entry.isShown, entry.source == message.text else {
                return nil
            }
            return entry.isLoading ? .loading : .translated(text: entry.text, entities: entry.entities)
        }
    }

    /// Shows the translations of these messages (an album's captions), or their original text again.
    public func toggle(context: AccountContext, messages: [EngineRawMessage], update: @escaping (EngineMessage.Id) -> Void, failed: @escaping (UndoOverlayContent) -> Void) {
        let toLang = self.ownLanguage(context: context)
        let hides = messages.contains(where: { self.state(context: context, message: $0) != nil })
        for message in messages {
            let key = Key(accountPeerId: context.account.peerId, messageId: message.id)
            let source = message.text
            let needsRequest = self.locked { () -> Bool in
                guard var entry = self.entries[key], entry.source == source else {
                    return false
                }
                entry.isShown = !hides
                var needsRequest = false
                if !hides, entry.translatedTo != toLang, !entry.isLoading {
                    entry.isLoading = true
                    needsRequest = true
                }
                self.entries[key] = entry
                return needsRequest
            }
            update(message.id)
            guard needsRequest else {
                continue
            }

            let finish: ((String, [MessageTextEntity])?) -> Void = { result in
                let isKnown = self.locked { () -> Bool in
                    guard var entry = self.entries[key], entry.source == source else {
                        return false
                    }
                    entry.isLoading = false
                    if let (text, entities) = result {
                        entry.text = text
                        entry.entities = entities
                        entry.translatedTo = toLang
                    } else {
                        entry.isShown = false
                    }
                    self.entries[key] = entry
                    return true
                }
                if isKnown {
                    update(message.id)
                }
                if result == nil {
                    failed(.info(title: nil, text: context.sharedContext.currentPresentationData.with { $0 }.strings.Login_UnknownError, timeout: nil, customUndoText: nil))
                }
            }
            let _ = (context.engine.messages.translate(text: source, toLang: toLang, entities: message.textEntitiesAttribute?.entities ?? [], messageId: message.id)
            |> deliverOnMainQueue).start(next: { result in
                if let result, !result.0.isEmpty {
                    finish(result)
                } else {
                    finish(nil)
                }
            }, error: { _ in
                finish(nil)
            })
        }
    }

    private func ownLanguage(context: AccountContext) -> String {
        var language = context.sharedContext.currentPresentationData.with { $0 }.strings.baseLanguageCode
        let rawSuffix = "-raw"
        if language.hasSuffix(rawSuffix) {
            language = String(language.dropLast(rawSuffix.count))
        }
        return normalizeTranslationLanguage(language)
    }

    private func followSettings(context: AccountContext) {
        let starts = self.locked { () -> Bool in
            let starts = !self.followsSettings
            self.followsSettings = true
            return starts
        }
        guard starts else {
            return
        }
        self.settingsDisposable = context.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.translationSettings]).start(next: { [weak self] sharedData in
            let settings = sharedData.entries[ApplicationSpecificSharedDataKeys.translationSettings]?.get(TranslationSettings.self) ?? TranslationSettings.defaultSettings
            self?.locked {
                self?.settings = settings
            }
        })
    }

    private func detectLanguage(message: EngineRawMessage) -> String {
        // links, names and code say nothing about the language
        let source = NSMutableString(string: message.text)
        let entities = (message.textEntitiesAttribute?.entities ?? []).sorted(by: { $0.range.lowerBound > $1.range.lowerBound })
        for entity in entities {
            switch entity.type {
            case .Pre, .Code, .Url, .Email, .Mention, .Hashtag, .BotCommand:
                let range = NSRange(location: entity.range.lowerBound, length: entity.range.count)
                if range.location >= 0, range.location + range.length <= source.length {
                    source.replaceCharacters(in: range, with: " ")
                }
            default:
                break
            }
        }
        let text = String((source as String).prefix(256))
        let letterCount = text.unicodeScalars.filter({ CharacterSet.letters.contains($0) }).count
        guard letterCount >= 2 else {
            return ""
        }
        self.recognizerLock.lock()
        defer {
            self.recognizerLock.unlock()
        }
        self.recognizer.processString(text)
        let found = self.recognizer.languageHypotheses(withMaximum: 3).max(by: { $0.value < $1.value })
        self.recognizer.reset()
        // a few letters are easily taken for another language
        guard let best = found, best.value >= (letterCount < 10 ? 0.85 : 0.5) else {
            return ""
        }
        let language = normalizeTranslationLanguage(best.key.rawValue)
        return supportedTranslationLanguages.contains(language) ? language : ""
    }
}
