import Foundation

/// Things the user does on the computer that the robot can react to. See SystemWatcher.
enum Happening: Equatable {
    case dragStarted(files: Bool), dragEnded(files: Bool)
    case keys(Int)                              // number of key presses since the last tick, never which ones
    case copied, scrolledWildly, busyMachine
    case appOpened(AppKind, String), appClosed(String)
    case diskAdded(String), diskRemoved
    case pluggedIn, unplugged, batteryLow
    case wokeUp
}

enum AppKind { case browser, code, music, chat, game, art, office, other }
