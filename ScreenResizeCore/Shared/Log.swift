import Foundation

private let logURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/Deskhand.log")
private let logLock = NSLock()
private let logStamp: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return formatter
}()

/// Logs to stderr and to `~/Library/Logs/Deskhand.log`. Problems are written
/// with an "ERROR" prefix. When the file passes 1 MB it is moved to
/// `Deskhand.log.1` and a new one is started. Safe to call from any thread.
///
/// Carried over from KeyBeat, where it was `klog`.
public func appLog(_ message: String) {
    logLock.lock(); defer { logLock.unlock() }
    let line = "\(logStamp.string(from: Date())) \(message)\n"
    FileHandle.standardError.write(Data(line.utf8))
    let fileManager = FileManager.default
    if let size = (try? fileManager.attributesOfItem(atPath: logURL.path))?[.size] as? Int,
       size > 1_000_000 {
        let old = logURL.appendingPathExtension("1")
        try? fileManager.removeItem(at: old)
        try? fileManager.moveItem(at: logURL, to: old)
    }
    if let handle = try? FileHandle(forWritingTo: logURL) {
        handle.seekToEndOfFile(); handle.write(Data(line.utf8)); try? handle.close()
    } else {
        try? Data(line.utf8).write(to: logURL)
    }
}
