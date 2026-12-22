enum Systemdienst {
    static func name(_ datei: String) -> String {
        let klein = datei.lowercased()
        return aufgaben.first { $0.anfaenge.contains { klein.hasPrefix($0) } }?.name ?? wort(de: "macOS-Dienst", en: "macOS service")
    }

    private static let aufgaben: [(name: String, anfaenge: [String])] = [
        (wort(de: "Bildschirmausgabe", en: "Display output"), ["windowserver", "windowmanager", "skylight", "corebrightnessd", "iomfb", "com.apple.ambientdisplay"]),
        (wort(de: "Spotlight-Suche", en: "Spotlight search"), ["mds", "mdworker", "mdwrite", "mdbulkimport", "corespotlight", "managedcorespotlight", "spotlight"]),
        (wort(de: "Dateiüberwachung", en: "File watching"), ["fseventsd", "filecoordinationd", "revisiond"]),
        (wort(de: "Virenschutz", en: "Malware protection"), ["xprotect", "syspolicyd", "amfid", "taskgated", "com.apple.codesigning", "sandboxd"]),
        (wort(de: "Zugriffsrechte", en: "Privacy permissions"), ["tccd", "authd", "coreauthd", "opendirectoryd", "usermanagerd", "logind"]),
        (wort(de: "Schlüsselbund", en: "Keychain"), ["securityd", "secd", "trustd", "secinitd", "ctkd", "ctkahp", "biometrickitd"]),
        (wort(de: "Apple Intelligence", en: "Apple Intelligence"), ["intelligence", "generative", "model", "siriinference", "aned", "aneuserd", "com.apple.modelmanager", "triald", "trialarchiving"]),
        ("Siri", ["siri", "assistantd", "suggestd", "corespeech", "duetexpertd", "knowledge", "biome", "contextstore"]),
        ("iCloud", ["cloudd", "bird", "cdpd", "com.apple.icloud", "syncdefaultsd", "fileproviderd", "accountsd", "appleaccountd", "akd"]),
        ("Time Machine", ["backupd", "timemachine"]),
        (wort(de: "Softwareupdate", en: "Software update"), ["softwareupdate", "mobileasset", "com.apple.mobilesoftwareupdate", "com.apple.mobileasset", "installd", "system_installd", "setstoreupdate", "commerce"]),
        ("Bluetooth", ["blued", "bluetooth", "btle", "iouserbluetooth", "audioaccessory"]),
        (wort(de: "WLAN", en: "Wi-Fi"), ["airportd", "wifi", "wireless", "com.apple.driverkit-applebcmwlan"]),
        (wort(de: "AirDrop und Handoff", en: "AirDrop and Handoff"), ["sharingd", "rapportd", "airplay", "airdrop", "useractivityd", "continuity", "remoted"]),
        (wort(de: "Netzwerk", en: "Network"), ["mdnsresponder", "configd", "nsurlsession", "symptomsd", "network", "nesession", "nehelper", "neagent", "netbiosd", "socketfilter", "apsd"]),
        (wort(de: "Ton", en: "Sound"), ["coreaudio", "audio", "systemsound", "mediaremote", "com.apple.audio"]),
        (wort(de: "Kamera", en: "Camera"), ["camera", "ptpcamera", "mscamera", "uvcassistant", "com.apple.cmio", "avconference"]),
        (wort(de: "Videowandlung", en: "Video processing"), ["vtencoder", "vtdecoder", "replayd"]),
        (wort(de: "Grafik", en: "Graphics"), ["mtl", "cvmserver"]),
        (wort(de: "Hintergrundbild", en: "Wallpaper"), ["wallpaper", "neptuneonewallpaper"]),
        (wort(de: "Fotos-Analyse", en: "Photo analysis"), ["photo", "mediaanalysis", "cloudphoto"]),
        (wort(de: "Mitteilungen", en: "Notifications"), ["usernot", "notificationcenter", "donotdisturb"]),
        (wort(de: "Kontrollzentrum", en: "Control Center"), ["controlcenter", "systemuiserver"]),
        (wort(de: "Anmeldung", en: "Login"), ["loginwindow", "screensaver", "lockout"]),
        (wort(de: "Tastatur und Maus", en: "Keyboard and mouse"), ["textinput", "imk", "com.apple.appleuserhid", "cursorui", "universalaccess", "hidd", "inputanalytics", "applespell"]),
        (wort(de: "Laufwerke", en: "Drives"), ["diskarbitration", "diskimages", "diskmanagement", "hdiejectd", "apfsd", "diskunmount", "fsck", "deleted", "automount", "autofs"]),
        (wort(de: "Vorschaubilder", en: "Previews and icons"), ["quicklook", "com.apple.quicklook", "qlpreview", "iconservices", "fontd", "fontworker"]),
        (wort(de: "Ortung", en: "Location"), ["locationd", "geod", "com.apple.geod", "routined", "findmy", "searchparty", "nearbyd"]),
        (wort(de: "Kalender und Kontakte", en: "Calendar and contacts"), ["calaccess", "contacts", "dataaccess", "remind", "peopled", "maild"]),
        (wort(de: "Bildschirmzeit", en: "Screen Time"), ["screentime", "familycontrols", "familycircle", "parentalcontrols", "usagetracking", "managedsettings"]),
        (wort(de: "Webseiten", en: "Web content"), ["com.apple.webkit", "com.apple.safari", "safari"]),
        (wort(de: "Virtuelle Maschine", en: "Virtual machine"), ["com.apple.virtualization"]),
        (wort(de: "Energie und Temperatur", en: "Power and temperature"), ["powerd", "perfpower", "thermalmonitor", "batterysettings"]),
        (wort(de: "Protokolle", en: "Logs"), ["logd", "syslogd"]),
        (wort(de: "Diagnose", en: "Diagnostics"), ["spindump", "reportcrash", "crashreporter", "systemstats", "sysmond", "analytics", "osanalytics", "diagnostics", "rtcreporting", "coresymbolication", "submitdiag", "tailspind", "sample", "feedbackd"]),
        (wort(de: "Systemstart", en: "System launcher"), ["launchd", "launchservices", "runningboard", "lsd", "smd", "pkd", "containermanager", "dasd", "xpcproxy", "backgroundtaskmanagement", "usereventagent", "coreservicesd"]),
        (wort(de: "Einstellungen", en: "Settings"), ["cfprefsd", "sharedfilelist", "distnoted", "notifyd"]),
    ]
}
