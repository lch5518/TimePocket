import XCTest
@testable import TimePocket

final class ProjectColorTests: XCTestCase {
    func testLegacyBackupWithoutColorDecodesAndAssignsDeterministicColors() throws {
        let p1 = UUID()
        let p2 = UUID()
        let p3 = UUID()
        let json = """
        {
          "version": 1,
          "projects": [
            { "id": "\(p1.uuidString)", "name": "Development", "archived": false },
            { "id": "\(p2.uuidString)", "name": "Meetings", "archived": false },
            { "id": "\(p3.uuidString)", "name": "Writing", "archived": false }
          ],
          "history": [],
          "showName": false,
          "shortcuts": {}
        }
        """
        let ledger = try Backup.parse(Data(json.utf8))
        XCTAssertEqual(ledger.projects.count, 3)
        XCTAssertNil(ledger.projects[0].color)
        XCTAssertNil(ledger.projects[1].color)
        XCTAssertNil(ledger.projects[2].color)

        let palette = ProjectColor.allCases
        XCTAssertEqual(ledger.projectColor(for: p1), palette[0])
        XCTAssertEqual(ledger.projectColor(for: p2), palette[1])
        XCTAssertEqual(ledger.projectColor(for: p3), palette[2])
        XCTAssertEqual(Set([ledger.projectColor(for: p1), ledger.projectColor(for: p2), ledger.projectColor(for: p3)]).count, 3)

        // Calling projectColor(for:) repeatedly is deterministic and does not mutate stored nil values.
        XCTAssertEqual(ledger.projectColor(for: p2), palette[1])
        XCTAssertNil(ledger.projects[1].color)
    }

    func testAutoAssignmentCyclesAcrossAllEightColors() throws {
        var ledger = Ledger()
        let palette = ProjectColor.allCases
        XCTAssertEqual(palette.count, 8)

        var ids: [UUID] = []
        for index in 0..<(palette.count * 2) {
            let id = try ledger.saveProject("Project \(index)")
            ids.append(id)
        }

        for index in 0..<palette.count {
            XCTAssertEqual(ledger.projectColor(for: ids[index]), palette[index])
            XCTAssertEqual(ledger.projectColor(for: ids[index + palette.count]), palette[index])
        }
        try ledger.validate()
    }

    func testNextAutoPicksLeastUsedColorInPaletteOrder() throws {
        var ledger = Ledger()
        let first = try ledger.saveProject("One")
        let second = try ledger.saveProject("Two")
        let third = try ledger.saveProject("Three")
        XCTAssertEqual(ledger.projectColor(for: first), .orange)
        XCTAssertEqual(ledger.projectColor(for: second), .amber)
        XCTAssertEqual(ledger.projectColor(for: third), .coral)

        // Customize second project away from amber; nextAuto should reclaim amber first.
        ledger.setProjectColor(.blue, for: second)
        XCTAssertEqual(ProjectColor.nextAuto(for: ledger.visible), .amber)
        let fourth = try ledger.saveProject("Four")
        XCTAssertEqual(ledger.projectColor(for: fourth), .amber)
    }

    func testCustomColorPersistsAcrossSQLiteReopenAndBackupRestore() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("colors.sqlite")

        var ledger = Ledger()
        let a = try ledger.saveProject("Design", color: .purple)
        let b = try ledger.saveProject("Code")
        ledger.setProjectColor(.teal, for: b)
        // Unknown ID should be a safe no-op.
        ledger.setProjectColor(.rose, for: UUID())

        do {
            let db = try Database(url: url)
            try db.save(ledger)
        }
        let reopened = try Database(url: url).load()
        XCTAssertEqual(reopened, ledger)
        XCTAssertEqual(reopened.projectColor(for: a), .purple)
        XCTAssertEqual(reopened.projectColor(for: b), .teal)

        let data = try Backup.export(reopened)
        let restored = try Backup.parse(data)
        XCTAssertEqual(restored, reopened)
        XCTAssertEqual(restored.projectColor(for: a), .purple)
        XCTAssertEqual(restored.projectColor(for: b), .teal)
    }

    func testRenamingAndArchivingPreserveProjectColor() throws {
        var ledger = Ledger()
        let id = try ledger.saveProject("Initial", color: .rose)
        XCTAssertEqual(ledger.projectColor(for: id), .rose)

        // Renaming without explicit color preserves existing color.
        try ledger.saveProject("Renamed", id: id)
        XCTAssertEqual(ledger.projectColor(for: id), .rose)

        // Archiving and restoring preserve existing color.
        try ledger.archive(id)
        XCTAssertEqual(ledger.projectColor(for: id), .rose)
        try ledger.archive(id)
        XCTAssertEqual(ledger.projectColor(for: id), .rose)

        // Explicit color update via saveProject updates color.
        try ledger.saveProject("Renamed Again", id: id, color: .green)
        XCTAssertEqual(ledger.projectColor(for: id), .green)
        try ledger.validate()
    }

    func testUnassignedReturnsNilAndLocalizedLabelsExist() {
        let ledger = Ledger()
        XCTAssertNil(ledger.projectColor(for: nil))
        XCTAssertNil(ledger.projectColor(for: UUID()))

        let englishLabels = ProjectColor.allCases.map { $0.label(in: .english) }
        let koreanLabels = ProjectColor.allCases.map { $0.label(in: .korean) }
        XCTAssertEqual(Set(englishLabels).count, ProjectColor.allCases.count)
        XCTAssertEqual(Set(koreanLabels).count, ProjectColor.allCases.count)
        XCTAssertTrue(englishLabels.allSatisfy { !$0.isEmpty })
        XCTAssertTrue(koreanLabels.allSatisfy { !$0.isEmpty })
    }

    @MainActor
    func testLegacyProjectColorsStayStableAcrossReorderArchiveAndRestore() throws {
        let a = Project(name: "Alpha", archived: false, color: nil)
        let b = Project(name: "Beta", archived: false, color: nil)
        let c = Project(name: "Gamma", archived: false, color: nil)
        let d = Project(name: "Delta", archived: false, color: nil)
        var legacy = Ledger()
        legacy.projects = [a, b, c, d]

        let db = try Database(url: nil)
        try db.save(legacy)
        let store = try FocusStore(db)
        XCTAssertEqual(store.ledger.projectColor(for: a.id), .orange)
        XCTAssertEqual(store.ledger.projectColor(for: b.id), .amber)
        XCTAssertEqual(store.ledger.projectColor(for: c.id), .coral)
        XCTAssertEqual(store.ledger.projectColor(for: d.id), .rose)
        XCTAssertTrue(store.ledger.projects.allSatisfy { $0.color != nil })

        // Reordering A to the end must NOT shift any project's color.
        try store.change { $0.reorder(IndexSet(integer: 0), to: 4) }
        XCTAssertEqual(store.ledger.projectColor(for: a.id), .orange)
        XCTAssertEqual(store.ledger.projectColor(for: b.id), .amber)
        XCTAssertEqual(store.ledger.projectColor(for: c.id), .coral)
        XCTAssertEqual(store.ledger.projectColor(for: d.id), .rose)

        // Archiving B must NOT shift remaining colors.
        try store.change { try $0.archive(b.id) }
        XCTAssertEqual(store.ledger.projectColor(for: b.id), .amber)
        XCTAssertEqual(store.ledger.projectColor(for: c.id), .coral)
        XCTAssertEqual(store.ledger.projectColor(for: d.id), .rose)

        // Restoring a legacy nil-color backup via commit materializes colors immediately.
        try store.commit(legacy)
        XCTAssertTrue(store.ledger.projects.allSatisfy { $0.color != nil })
        try store.change { $0.reorder(IndexSet(integer: 0), to: 4) }
        XCTAssertEqual(store.ledger.projectColor(for: a.id), .orange)
        XCTAssertEqual(store.ledger.projectColor(for: b.id), .amber)
    }
}
