import Foundation

/// The placement test's question bank: about 400 reviewed items, 66 per level
/// across five skills, each with four choices. Built by
/// Scripts/build_placement_bank.py into Resources/Placement/placement_bank.json.
enum PlacementQuestionBank {
    private struct File: Decodable {
        let version: Int
        let items: [PlacementQuestion]
    }

    private static let kept = ContentCache<[PlacementQuestion]> { (try? ContentFiles.shared.read("placement_bank", decode)) ?? [] }
    static var all: [PlacementQuestion] { kept.value }

    static func decode(_ data: Data) throws -> [PlacementQuestion] {
        let items = try JSONDecoder().decode(File.self, from: data).items
        guard !items.isEmpty else { throw ContentFiles.ReadError.missing }
        return items
    }

    static func questions(for level: CEFRLevel) -> [PlacementQuestion] {
        all.filter { $0.level == level }
    }
}
