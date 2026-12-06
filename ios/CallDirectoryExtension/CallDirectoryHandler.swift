import CallKit
import Foundation
import SQLite3

final class CallDirectoryHandler: CXCallDirectoryProvider {
  private let appGroup = "group.com.example.bcall"

  override func beginRequest(with context: CXCallDirectoryExtensionContext) {
    guard let container = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: appGroup
    ) else {
      context.cancelRequest(withError: Self.error("BCall App Group is unavailable."))
      return
    }
    let databaseURL = container.appendingPathComponent("bcall.db")
    var database: OpaquePointer?
    guard sqlite3_open_v2(
      databaseURL.path,
      &database,
      SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
      nil
    ) == SQLITE_OK, let database else {
      if let database { sqlite3_close(database) }
      context.cancelRequest(withError: Self.error("BCall caller list is not available."))
      return
    }
    defer { sqlite3_close(database) }
    sqlite3_busy_timeout(database, 5000)

    do {
      try Self.ensureIdentityColumns(database)
      let currentVersion = try Self.syncVersion(database, key: "finished_list_version")
      let extensionVersion = try Self.syncVersion(database, key: "call_directory_version")
      let blockRevision = try Self.syncVersion(database, key: "call_directory_block_revision")
      let extensionBlockRevision = try Self.syncVersion(
        database,
        key: "call_directory_extension_block_revision"
      )
      let changes = try Self.changes(database, after: extensionVersion)
      let requiresReload = !context.isIncremental ||
        changes.contains(where: { $0.operation == "reload" }) ||
        blockRevision != extensionBlockRevision

      if requiresReload {
        context.removeAllIdentificationEntries()
        context.removeAllBlockingEntries()
        try Self.addAllBlockedNumbers(database, to: context)
        try Self.addAllIdentities(database, to: context)
      } else {
        try Self.apply(changes, database: database, to: context)
      }

      try Self.setSyncVersion(database, key: "call_directory_version", value: currentVersion)
      try Self.setSyncVersion(
        database,
        key: "call_directory_extension_block_revision",
        value: blockRevision
      )
      try Self.deleteChanges(database, through: currentVersion)
      context.completeRequest()
    } catch {
      context.cancelRequest(withError: error)
    }
  }

  private static func addAllBlockedNumbers(
    _ database: OpaquePointer,
    to context: CXCallDirectoryExtensionContext
  ) throws {
    try query(
      database,
      sql: """
        SELECT REPLACE(key, 'blocked:', '')
        FROM local_settings
        WHERE key LIKE 'blocked:%' AND value = 'true'
        ORDER BY CAST(REPLACE(REPLACE(key, 'blocked:', ''), '+', '') AS INTEGER) ASC
      """
    ) { statement in
      guard let phone = Self.phoneNumber(sqlite3_column_text(statement, 0)) else { return }
      context.addBlockingEntry(withNextSequentialPhoneNumber: phone)
    }
  }

  private static func addAllIdentities(
    _ database: OpaquePointer,
    to context: CXCallDirectoryExtensionContext
  ) throws {
    let showCallerNames = try Self.shouldShowCallerNames(database)
    try query(
      database,
      sql: """
        SELECT phone_e164, last_name, prename, source, verified
        FROM finished_identity
        ORDER BY CAST(REPLACE(phone_e164, '+', '') AS INTEGER) ASC
      """
    ) { statement in
      guard let phone = Self.phoneNumber(sqlite3_column_text(statement, 0)),
            let lastName = Self.text(sqlite3_column_text(statement, 1)) else { return }
      let prename = Self.text(sqlite3_column_text(statement, 2)) ?? ""
      let source = Self.text(sqlite3_column_text(statement, 3)) ?? ""
      let verified = sqlite3_column_int(statement, 4) == 1
      context.addIdentificationEntry(
        withNextSequentialPhoneNumber: phone,
        label: Self.identityLabel(
          lastName: lastName,
          prename: prename,
          source: source,
          verified: verified,
          showCallerNames: showCallerNames
        )
      )
    }
  }

  private static func apply(
    _ changes: [Change],
    database: OpaquePointer,
    to context: CXCallDirectoryExtensionContext
  ) throws {
    let changedPhones = changes.filter { $0.operation != "reload" }
    for change in changedPhones where change.operation == "delete" || change.operation == "upsert" {
      if let phone = Self.number(change.phone) {
        context.removeIdentificationEntry(withPhoneNumber: phone)
      }
    }
    let upserts = changedPhones
      .filter { $0.operation == "upsert" }
      .compactMap { $0.phone }
      .sorted { Self.number($0, defaultValue: 0) < Self.number($1, defaultValue: 0) }
    let showCallerNames = try Self.shouldShowCallerNames(database)
    for rawPhone in upserts {
      guard let number = Self.number(rawPhone) else { continue }
      try query(
        database,
        sql: """
          SELECT last_name, prename, source, verified
          FROM finished_identity
          WHERE phone_e164 = ?
          LIMIT 1
        """,
        bindings: [rawPhone]
      ) { statement in
        guard let lastName = Self.text(sqlite3_column_text(statement, 0)) else { return }
        let prename = Self.text(sqlite3_column_text(statement, 1)) ?? ""
        let source = Self.text(sqlite3_column_text(statement, 2)) ?? ""
        let verified = sqlite3_column_int(statement, 3) == 1
        context.addIdentificationEntry(
          withNextSequentialPhoneNumber: number,
          label: Self.identityLabel(
            lastName: lastName,
            prename: prename,
            source: source,
            verified: verified,
            showCallerNames: showCallerNames
          )
        )
      }
    }
  }

  private static func shouldShowCallerNames(_ database: OpaquePointer) throws -> Bool {
    var allowed = false
    try query(
      database,
      sql: "SELECT value FROM local_settings WHERE key = ? LIMIT 1",
      bindings: ["show_caller_names_on_lock_screen"]
    ) { statement in
      allowed = Self.text(sqlite3_column_text(statement, 0)) == "true"
    }
    return allowed
  }

  private static func identityLabel(
    lastName: String,
    prename: String,
    source: String,
    verified: Bool,
    showCallerNames: Bool
  ) -> String {
    guard showCallerNames else { return "BCall verified caller" }
    let name = lastName
    let details = source == "business"
      ? [prename, "Verified business"].filter { !$0.isEmpty }
      : [prename].filter { !$0.isEmpty }
    let displayName = [name].filter { !$0.isEmpty } + details
    let labelText = displayName.joined(separator: " · ")
    let label = verified ? "✓ \(labelText)" : labelText
    return String(label.prefix(64))
  }

  private static func ensureIdentityColumns(_ database: OpaquePointer) throws {
    for table in ["finished_identity", "finished_identity_staging"] {
      var columns = Set<String>()
      try query(database, sql: "PRAGMA table_info(\(table))") { statement in
        if let name = Self.text(sqlite3_column_text(statement, 1)) {
          columns.insert(name)
        }
      }
      if !columns.contains("source") {
        try execute(
          database,
          sql: "ALTER TABLE \(table) ADD COLUMN source TEXT NOT NULL DEFAULT ''",
          bindings: []
        )
      }
      if !columns.contains("verified") {
        try execute(
          database,
          sql: "ALTER TABLE \(table) ADD COLUMN verified INTEGER NOT NULL DEFAULT 1",
          bindings: []
        )
      }
    }
  }

  private static func changes(_ database: OpaquePointer, after version: Int) throws -> [Change] {
    var result: [Change] = []
    try query(
      database,
      sql: """
        SELECT phone_e164, operation, version
        FROM finished_identity_changes
        WHERE version > ?
        ORDER BY version ASC, CAST(REPLACE(phone_e164, '+', '') AS INTEGER) ASC
      """,
      bindings: [version]
    ) { statement in
      result.append(
        Change(
          phone: Self.text(sqlite3_column_text(statement, 0)) ?? "",
          operation: Self.text(sqlite3_column_text(statement, 1)) ?? "",
          version: Int(sqlite3_column_int64(statement, 2))
        )
      )
    }
    return result
  }

  private static func syncVersion(_ database: OpaquePointer, key: String) throws -> Int {
    var value = 0
    try query(
      database,
      sql: "SELECT value FROM sync_state WHERE key = ? LIMIT 1",
      bindings: [key]
    ) { statement in
      value = Int(Self.text(sqlite3_column_text(statement, 0)) ?? "") ?? 0
    }
    return value
  }

  private static func setSyncVersion(
    _ database: OpaquePointer,
    key: String,
    value: Int
  ) throws {
    try execute(
      database,
      sql: """
        INSERT INTO sync_state(key, value) VALUES(?, ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value
      """,
      bindings: [key, String(value)]
    )
  }

  private static func deleteChanges(_ database: OpaquePointer, through version: Int) throws {
    try execute(
      database,
      sql: "DELETE FROM finished_identity_changes WHERE version <= ?",
      bindings: [String(version)]
    )
  }

  private static func query(
    _ database: OpaquePointer,
    sql: String,
    bindings: [String] = [],
    row: (OpaquePointer) throws -> Void
  ) throws {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
          let statement else {
      throw Self.error("Could not read the BCall caller list.")
    }
    defer { sqlite3_finalize(statement) }
    for (index, binding) in bindings.enumerated() {
      sqlite3_bind_text(statement, Int32(index + 1), binding, -1, SQLITE_TRANSIENT)
    }
    while sqlite3_step(statement) == SQLITE_ROW {
      try row(statement)
    }
  }

  private static func execute(
    _ database: OpaquePointer,
    sql: String,
    bindings: [String]
  ) throws {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
          let statement else {
      throw Self.error("Could not update the BCall caller list.")
    }
    defer { sqlite3_finalize(statement) }
    for (index, binding) in bindings.enumerated() {
      sqlite3_bind_text(statement, Int32(index + 1), binding, -1, SQLITE_TRANSIENT)
    }
    guard sqlite3_step(statement) == SQLITE_DONE else {
      throw Self.error("Could not update the BCall caller list.")
    }
  }

  private static func phoneNumber(_ value: UnsafePointer<UInt8>?) -> CXCallDirectoryPhoneNumber? {
    guard let value else { return nil }
    return number(String(cString: value))
  }

  private static func number(_ value: String, defaultValue: Int64? = nil) -> CXCallDirectoryPhoneNumber? {
    let digits = value.filter(\.isNumber)
    if let number = Int64(digits) { return number }
    return defaultValue
  }

  private static func text(_ value: UnsafePointer<UInt8>?) -> String? {
    guard let value else { return nil }
    return String(cString: value)
  }

  private static func error(_ message: String) -> NSError {
    NSError(
      domain: "com.example.bcall.CallDirectory",
      code: 1,
      userInfo: [NSLocalizedDescriptionKey: message]
    )
  }

  private struct Change {
    let phone: String
    let operation: String
    let version: Int
  }
}
