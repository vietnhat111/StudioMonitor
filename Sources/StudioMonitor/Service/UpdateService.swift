import AppKit
import Foundation
import StudioCore

/// Trạng thái cập nhật hiển thị trên giao diện.
enum UpdateState: Equatable {
    case idle
    case checking
    case upToDate(checkedAt: Date)
    case available(ReleaseInfo)
    case downloading(ReleaseInfo, progress: Double)
    case installing(ReleaseInfo)
    case failed(String)
}

/// Kiểm tra bản mới trên GitHub Releases, tải .zip, kiểm tra, rồi thay app và mở lại.
/// Cách thay: một script nhỏ chạy sau khi app thoát — đổi tên bản cũ thành bản sao lưu, chép bản mới vào
/// đúng chỗ, lỗi thì khôi phục bản cũ, thành công thì xoá bản cũ và mở bản mới.
final class UpdateService: NSObject, URLSessionDownloadDelegate {
    /// Danh sách bản phát hành gần nhất (gồm cả bản thử); chọn bản phù hợp bằng ReleaseSelector.
    static let releasesURL = URL(string: "https://api.github.com/repos/vietnhat111/StudioMonitor/releases?per_page=20")!
    static let releasesPageURL = URL(string: "https://github.com/vietnhat111/StudioMonitor/releases")!
    private static let bundleID = "com.vietnhat.StudioMonitor"

    /// Gọi trên main thread mỗi khi trạng thái đổi.
    var onStateChange: ((UpdateState) -> Void)?
    /// Chỉ đọc/ghi trên main thread (dùng `setState` từ luồng khác).
    private(set) var state: UpdateState = .idle {
        didSet { onStateChange?(state) }
    }

    private func setState(_ s: UpdateState) {
        if Thread.isMainThread { state = s } else { DispatchQueue.main.async { self.state = s } }
    }

    private var session: URLSession!
    private var pendingRelease: ReleaseInfo?
    private var timer: Timer?

    var currentVersion: AppVersion {
        let info = Bundle.main.infoDictionary
        return AppVersion.parse(info?["CFBundleShortVersionString"] as? String ?? "0.0.0",
                                build: info?["CFBundleVersion"] as? String) ?? AppVersion(major: 0, minor: 0, patch: 0)
    }

    override init() {
        super.init()
        session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: .main)
    }

    /// Lên lịch tự kiểm tra (gọi trên main).
    /// `options` đọc lại cài đặt mỗi lần kiểm tra: (tự cài, nhận bản thử).
    func schedule(enabled: Bool, options: @escaping () -> (autoInstall: Bool, beta: Bool)) {
        timer?.invalidate()
        timer = nil
        guard enabled else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + MonitorDefaults.firstUpdateCheckDelay) { [weak self] in
            let o = options()
            self?.check(userInitiated: false, autoInstall: o.autoInstall, allowPrerelease: o.beta)
        }
        timer = Timer.scheduledTimer(withTimeInterval: MonitorDefaults.updateCheckInterval, repeats: true) { [weak self] _ in
            let o = options()
            self?.check(userInitiated: false, autoInstall: o.autoInstall, allowPrerelease: o.beta)
        }
    }

    func check(userInitiated: Bool, autoInstall: Bool, allowPrerelease: Bool) {
        switch state {
        case .checking, .downloading, .installing: return
        default: break
        }
        state = .checking
        var request = URLRequest(url: Self.releasesURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("StudioMonitor/\(currentVersion.short)", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: request) { [weak self] data, response, error in
            guard let self else { return }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard error == nil, status == 200, let data,
                  let releases = Self.decodeReleases(data) else {
                self.state = userInitiated
                    ? .failed(Self.describe(status: status, error: error))
                    : .idle
                return
            }
            if let release = ReleaseSelector.best(releases, over: self.currentVersion,
                                                  allowPrerelease: allowPrerelease) {
                self.state = .available(release)
                if autoInstall { self.install(release) }
            } else {
                self.state = .upToDate(checkedAt: Date())
            }
        }.resume()
    }

    /// Bỏ qua từng mục hỏng thay vì bỏ cả danh sách.
    private static func decodeReleases(_ data: Data) -> [ReleaseInfo]? {
        guard let items = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return nil }
        return items.compactMap { item in
            (try? JSONSerialization.data(withJSONObject: item)).flatMap { try? JSONDecoder().decode(ReleaseInfo.self, from: $0) }
        }
    }

    private static func describe(status: Int, error: Error?) -> String {
        if let error { return "Không kết nối được GitHub: \(error.localizedDescription)" }
        switch status {
        case 404: return "Chưa tìm thấy bản phát hành (repo cần để Public)."
        case 403: return "GitHub tạm giới hạn lượt kiểm tra, thử lại sau."
        default: return "Kiểm tra cập nhật thất bại (mã \(status))."
        }
    }

    // MARK: Tải và cài

    func install(_ release: ReleaseInfo) {
        guard let asset = release.zipAsset else { state = .failed("Bản phát hành thiếu file .zip."); return }
        guard Self.canReplaceApp else {
            state = .failed("Không có quyền ghi vào thư mục chứa app. Hãy cài thủ công từ trang Releases.")
            return
        }
        pendingRelease = release
        state = .downloading(release, progress: 0)
        session.downloadTask(with: asset.downloadURL).resume()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let release = pendingRelease, totalBytesExpectedToWrite > 0 else { return }
        state = .downloading(release, progress: Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let release = pendingRelease else { return }
        // File tạm bị xoá khi hàm này kết thúc → chuyển đi ngay.
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("StudioMonitorUpdate-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let zip = work.appendingPathComponent("update.zip")
            try FileManager.default.moveItem(at: location, to: zip)
            state = .installing(release)
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.prepareAndRelaunch(zip: zip, work: work, release: release)
            }
        } catch {
            state = .failed("Không lưu được file tải về: \(error.localizedDescription)")
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, task is URLSessionDownloadTask else { return }
        state = .failed("Tải bản mới thất bại: \(error.localizedDescription)")
    }

    private func prepareAndRelaunch(zip: URL, work: URL, release: ReleaseInfo) {
        let unpacked = work.appendingPathComponent("unpacked", isDirectory: true)
        guard Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, unpacked.path]) == 0,
              let newApp = (try? FileManager.default.contentsOfDirectory(at: unpacked, includingPropertiesForKeys: nil))?
                .first(where: { $0.pathExtension == "app" }) else {
            setState(.failed("Giải nén bản mới thất bại."))
            return
        }
        // Kiểm tra đúng app, đúng phiên bản, chữ ký nguyên vẹn trước khi đụng tới bản đang chạy.
        let info = NSDictionary(contentsOf: newApp.appendingPathComponent("Contents/Info.plist"))
        let newVersion = AppVersion.parse(info?["CFBundleShortVersionString"] as? String ?? "",
                                          build: info?["CFBundleVersion"] as? String)
        guard info?["CFBundleIdentifier"] as? String == Self.bundleID,
              let newVersion, newVersion > currentVersion,
              Self.run("/usr/bin/codesign", ["--verify", "--deep", newApp.path]) == 0 else {
            setState(.failed("Bản tải về không hợp lệ, đã huỷ cập nhật."))
            return
        }
        let script = work.appendingPathComponent("install.sh")
        do {
            try Self.installScript.write(to: script, atomically: true, encoding: .utf8)
        } catch {
            setState(.failed("Không tạo được bước cài đặt."))
            return
        }
        let target = Bundle.main.bundleURL
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [script.path, String(ProcessInfo.processInfo.processIdentifier),
                             newApp.path, target.path, work.path]
        do {
            try process.run()
        } catch {
            setState(.failed("Không chạy được bước cài đặt."))
            return
        }
        UserDefaults.standard.set(release.tag, forKey: UpdateService.justInstalledKey)
        UserDefaults.standard.set(release.notes, forKey: UpdateService.justInstalledNotesKey)
        DispatchQueue.main.async { AppQuit.quit() }
    }

    /// Tag vừa cài (để lần mở sau hiện "Có gì mới").
    static let justInstalledKey = "update.justInstalledTag"
    static let justInstalledNotesKey = "update.justInstalledNotes"

    private static var canReplaceApp: Bool {
        FileManager.default.isWritableFile(atPath: Bundle.main.bundleURL.deletingLastPathComponent().path)
    }

    @discardableResult
    private static func run(_ tool: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }

    /// $1 pid app cũ · $2 app mới · $3 nơi cài · $4 thư mục tạm.
    private static let installScript = """
    #!/bin/sh
    PID="$1"; NEW="$2"; DEST="$3"; WORK="$4"
    i=0
    while kill -0 "$PID" 2>/dev/null && [ $i -lt 100 ]; do sleep 0.2; i=$((i+1)); done
    # App cũ không chịu thoát thì buộc đóng, nếu không lệnh mở bên dưới chỉ gọi lại bản cũ.
    if kill -0 "$PID" 2>/dev/null; then kill "$PID"; sleep 1; kill -9 "$PID" 2>/dev/null; fi
    BACKUP="$DEST.old-$$"
    if [ -e "$DEST" ]; then mv "$DEST" "$BACKUP" || { open "$DEST"; exit 1; }; fi
    if /usr/bin/ditto "$NEW" "$DEST"; then
      rm -rf "$BACKUP"
    else
      rm -rf "$DEST"; mv "$BACKUP" "$DEST"
    fi
    /usr/bin/xattr -dr com.apple.quarantine "$DEST" 2>/dev/null
    open "$DEST"
    rm -rf "$WORK"
    """
}
