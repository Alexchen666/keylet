import Foundation

/// Fetches exchange rates in the background and caches them. This is Keylet's only network request,
/// and it is always the same one: nothing you type is sent.
@MainActor
final class RateStore {
    private(set) var rates: Rates?
    private let url = URL(string: "https://api.frankfurter.dev/v2/rates?base=USD")!
    private let file: URL
    private var fetching = false
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral   // no cookies, nothing else stored
        c.waitsForConnectivity = true               // offline: wait, rather than waste the day's request
        return URLSession(configuration: c)
    }()

    init() {
        file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Keylet/rates.json")
        rates = (try? Data(contentsOf: file)).flatMap { Rates($0) }
        refresh()
    }

    func refresh() {
        guard !fetching, Rates.isDue(last: UserDefaults.standard.object(forKey: "ratesChecked") as? Date, now: Date()) else { return }
        fetching = true
        let file = self.file
        session.dataTask(with: url) { [weak self] data, response, _ in
            var fresh: Rates?
            if let data = data, (response as? HTTPURLResponse)?.statusCode == 200, let r = Rates(data) {
                fresh = r
                try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                         attributes: [.posixPermissions: 0o700])
                try? data.write(to: file, options: .atomic)
            }
            DispatchQueue.main.async {
                UserDefaults.standard.set(Date(), forKey: "ratesChecked")
                if let r = fresh { self?.rates = r }   // after a failure, keep using the old ones
                self?.fetching = false
            }
        }.resume()
    }
}
