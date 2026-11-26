import os

/// Log visibili in Console.app o con:
/// `log stream --predicate 'subsystem == "me.eurus.newreg"' --level debug`
/// Non vengono mai registrati password, token o dati personali.
public enum Log {
    public static let api = Logger(subsystem: "me.eurus.newreg", category: "api")
    public static let sync = Logger(subsystem: "me.eurus.newreg", category: "sync")
    public static let app = Logger(subsystem: "me.eurus.newreg", category: "app")
}
