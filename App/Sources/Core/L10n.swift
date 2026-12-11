import Foundation

/// Localized display strings grouped by where they are used.
enum L10n {
    private static func string(_ key: String) -> String {
        NSLocalizedString(key, comment: "")
    }

    enum Common {
        static let done = L10n.string("common.done")
        static let cancel = L10n.string("common.cancel")
        static let ok = L10n.string("common.ok")
        static let delete = L10n.string("common.delete")
        static let close = L10n.string("common.close")
    }

    enum Tabs {
        static let library = L10n.string("tabs.library")
        static let multiplayer = L10n.string("tabs.multiplayer")
        static let settings = L10n.string("tabs.settings")
    }

    enum Library {
        static let title = L10n.string("library.title")
        static let search = L10n.string("library.search")
        static let importGames = L10n.string("library.importGames")
        static let allGames = L10n.string("library.allGames")
        static let myGames = L10n.string("library.myGames")
        static let bundledGames = L10n.string("library.bundledGames")
        static let bundledDescription = L10n.string("library.bundledDescription")
        static let continuePlaying = L10n.string("library.continuePlaying")
        static let loadRecentSave = L10n.string("library.loadRecentSave")
        static let hideFromLibrary = L10n.string("library.hideFromLibrary")
        static let noSearchResults = L10n.string("library.noSearchResults")
    }

    enum EmptyState {
        static let title = L10n.string("emptyState.title")
        static let message = L10n.string("emptyState.message")
        static let chooseFiles = L10n.string("emptyState.chooseFiles")
        static let tryBundledGames = L10n.string("emptyState.tryBundledGames")
    }

    enum Onboarding {
        static let welcome = L10n.string("onboarding.welcome")
        static let welcomeMessage = L10n.string("onboarding.welcomeMessage")
        static let importTitle = L10n.string("onboarding.importTitle")
        static let importMessage = L10n.string("onboarding.importMessage")
        static let controlsTitle = L10n.string("onboarding.controlsTitle")
        static let controlsMessage = L10n.string("onboarding.controlsMessage")
        static let next = L10n.string("onboarding.next")
        static let skip = L10n.string("onboarding.skip")
        static let getStarted = L10n.string("onboarding.getStarted")
    }

    enum Settings {
        static let title = L10n.string("settings.title")
        static let skinsAndLayout = L10n.string("settings.skinsAndLayout")
        static let graphics = L10n.string("settings.graphics")
        static let performanceAndSaves = L10n.string("settings.performanceAndSaves")
        static let developerOptions = L10n.string("settings.developerOptions")
        static let soundAndMicrophone = L10n.string("settings.soundAndMicrophone")
        static let controlsAndControllers = L10n.string("settings.controlsAndControllers")
        static let systemFiles = L10n.string("settings.systemFiles")
        static let multiplayer = L10n.string("settings.multiplayer")
        static let importAndInstall = L10n.string("settings.importAndInstall")
        static let about = L10n.string("settings.about")
        static let licenses = L10n.string("settings.licenses")
    }

    enum Skins {
        static let classic = L10n.string("skins.classic")
        static let minimalFlex = L10n.string("skins.minimalFlex")
        static let builtIn = L10n.string("skins.builtIn")
        static let classicDescription = L10n.string("skins.classicDescription")
        static let minimalFlexDescription = L10n.string("skins.minimalFlexDescription")
        static let selected = L10n.string("skins.selected")
        static let defaultLayout = L10n.string("skins.defaultLayout")
        static let sideBySide = L10n.string("skins.sideBySide")
        static let largeSmall = L10n.string("skins.largeSmall")
        static let singleTop = L10n.string("skins.singleTop")
        static let singleBottom = L10n.string("skins.singleBottom")
    }

    enum Pause {
        static let title = L10n.string("pause.title")
        static let resume = L10n.string("pause.resume")
        static let quickSave = L10n.string("pause.quickSave")
        static let quickLoad = L10n.string("pause.quickLoad")
        static let fastForward = L10n.string("pause.fastForward")
        static let saveHelp = L10n.string("pause.saveHelp")
        static let options = L10n.string("pause.options")
        static let multiplayer = L10n.string("pause.multiplayer")
        static let quitGame = L10n.string("pause.quitGame")
        static let quit = L10n.string("pause.quit")
        static let quitMessage = L10n.string("pause.quitMessage")
        static let swapScreens = L10n.string("pause.swapScreens")
        static let layout = L10n.string("pause.layout")
    }

    enum Pro {
        static let title = L10n.string("pro.title")
        static let upgrade = L10n.string("pro.upgrade")
        static let oneTimePurchase = L10n.string("pro.oneTimePurchase")
        static let restorePurchases = L10n.string("pro.restorePurchases")
        static let premiumSkins = L10n.string("pro.premiumSkins")
        static let cloudBackup = L10n.string("pro.cloudBackup")
        static let advancedGraphics = L10n.string("pro.advancedGraphics")
        static let cheats = L10n.string("pro.cheats")
        static let customCovers = L10n.string("pro.customCovers")
    }

    enum Error {
        static let couldNotLaunch = L10n.string("error.couldNotLaunch")
        static let importFailed = L10n.string("error.importFailed")
        static let skinImportFailed = L10n.string("error.skinImportFailed")
        static let invalidSkinArchive = L10n.string("error.invalidSkinArchive")
        static let missingSkinManifest = L10n.string("error.missingSkinManifest")
        static let unsupportedSkinCompression = L10n.string("error.unsupportedSkinCompression")
        static let saveFailed = L10n.string("error.saveFailed")
        static let loadFailed = L10n.string("error.loadFailed")
        static let purchaseFailed = L10n.string("error.purchaseFailed")
        static let restoreFailed = L10n.string("error.restoreFailed")
    }
}
