import Foundation

/// The placement test's question bank: about 400 reviewed items, 66 per level
/// across five skills, each with four choices. Built by
/// Scripts/build_placement_bank.py into Resources/Placement/placement_bank.json.
enum PlacementQuestionBank {
    private struct File: Decodable {
        let version: Int
        let items: [PlacementQuestion]
    }

    static let all: [PlacementQuestion] = load()

    static func load(from url: URL? = nil) -> [PlacementQuestion] {
        guard let url = url ?? bundledURL, let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return file.items
    }

    private static var bundledURL: URL? {
        if let url = Bundle.main.url(forResource: "placement_bank", withExtension: "json", subdirectory: "Placement")
            ?? Bundle.main.url(forResource: "placement_bank", withExtension: "json") {
            return url
        }
        // Command-line validation outside the app bundle.
        if let root = ProcessInfo.processInfo.environment["ENGLISHNOVA_ROOT"] {
            return URL(fileURLWithPath: root + "/EnglishNova/Resources/Placement/placement_bank.json")
        }
        return nil
    }

    static func questions(for level: CEFRLevel) -> [PlacementQuestion] {
        all.filter { $0.level == level }
    }
}
