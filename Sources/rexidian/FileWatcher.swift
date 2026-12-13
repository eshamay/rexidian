import Foundation

/// Calls `onChange` (debounced) when a file is written, replaced, or renamed.
///
/// Editors often save by writing a new file and renaming it over the old one,
/// which leaves a watcher on the old inode. On delete or rename the watcher
/// re-opens the path, so live reload keeps working.
@MainActor
final class FileWatcher {
    private let url: URL
    private let debounce: TimeInterval
    private let onChange: @MainActor () -> Void
    private var source: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?

    init(url: URL, debounce: TimeInterval = 0.1, onChange: @escaping @MainActor () -> Void) {
        self.url = url
        self.debounce = debounce
        self.onChange = onChange
        open()
    }

    private func open(attempt: Int = 0) {
        source?.cancel()
        source = nil
        let fd = Darwin.open(url.path, O_EVTONLY)
        guard fd >= 0 else {
            // The file may be mid-replace; try again for about two seconds.
            if attempt < 20 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                    MainActor.assumeIsolated { self?.open(attempt: attempt + 1) }
                }
            }
            return
        }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd,
                                                            eventMask: [.write, .extend, .delete, .rename, .attrib],
                                                            queue: .main)
        src.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let src = self.source else { return }
                let flags = src.data
                if flags.contains(.delete) || flags.contains(.rename) {
                    self.open()
                }
                self.schedule()
            }
        }
        src.setCancelHandler { close(fd) }
        source = src
        src.resume()
    }

    private func schedule() {
        pending?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.onChange() }
        }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + debounce, execute: item)
    }

    func stop() {
        pending?.cancel()
        source?.cancel()
        source = nil
    }
}
