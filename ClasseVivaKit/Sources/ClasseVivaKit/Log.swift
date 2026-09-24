import os

/// Log visibili in Console.app o con:
/// `log stream --predicate 'subsystem == "local.classeviva.mac"' --level debug`
/// Non vengono mai registrati password, token o dati personali.
public enum Log {
    public static let api = Logger(subsystem: "local.classeviva.mac", category: "api")
    public static let sync = Logger(subsystem: "local.classeviva.mac", category: "sync")
    public static let app = Logger(subsystem: "local.classeviva.mac", category: "app")
}
