import CoreGraphics
import XCTest
@testable import ZoneKit

final class GeometryTests: XCTestCase {
    func testFrameAppliesFullGapAtEdgesAndHalfGapBetweenZones() {
        let area = CGRect(x: 0, y: 25, width: 3000, height: 1000)
        let zones = Presets.columns(2)

        let left = Geometry.frame(for: zones[0], in: area, gap: 10)
        let right = Geometry.frame(for: zones[1], in: area, gap: 10)

        XCTAssertEqual(left, CGRect(x: 10, y: 35, width: 1485, height: 980))
        XCTAssertEqual(right, CGRect(x: 1505, y: 35, width: 1485, height: 980))
        // Espaço entre as janelas igual ao gap.
        XCTAssertEqual(right.minX - left.maxX, 10)
    }

    func testFrameWithoutGapCoversWholeArea() {
        let area = CGRect(x: 100, y: 0, width: 2560, height: 1440)
        let full = Geometry.frame(for: Zone(x: 0, y: 0, width: 1, height: 1), in: area, gap: 0)
        XCTAssertEqual(full, area)
    }

    func testZoneIndexPrefersSmallestOverlappingZone() {
        let big = Zone(x: 0, y: 0, width: 1, height: 1)
        let small = Zone(x: 0.4, y: 0.4, width: 0.2, height: 0.2)
        XCTAssertEqual(Geometry.zoneIndex(at: CGPoint(x: 0.5, y: 0.5), in: [big, small]), 1)
        XCTAssertEqual(Geometry.zoneIndex(at: CGPoint(x: 0.1, y: 0.1), in: [big, small]), 0)
        XCTAssertNil(Geometry.zoneIndex(at: CGPoint(x: 0.1, y: 0.1), in: [small]))
    }

    func testUnionSpansZones() {
        let zones = Presets.columns(4)
        XCTAssertEqual(Geometry.union([zones[1], zones[2]]), CGRect(x: 0.25, y: 0, width: 0.5, height: 1))
        XCTAssertNil(Geometry.union([]))
    }

    func testFlipYIsItsOwnInverse() {
        let r = CGRect(x: 10, y: 20, width: 300, height: 400)
        let flipped = Geometry.flipY(r, primaryScreenHeight: 1000)
        XCTAssertEqual(flipped, CGRect(x: 10, y: 580, width: 300, height: 400))
        XCTAssertEqual(Geometry.flipY(flipped, primaryScreenHeight: 1000), r)
    }

    func testSplit() {
        let parts = Geometry.split(Zone(x: 0.5, y: 0, width: 0.5, height: 1), axis: .horizontal, parts: 2)
        XCTAssertEqual(parts.map(\.rect), [
            CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5),
            CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5),
        ])
    }

    // Caso real: tela 1680 de largura, terços com gap 8, Safari com largura mínima 574.
    func testFitAlignsOversizedWindowToOuterEdgeOfRightZone() {
        let bounds = CGRect(x: 8, y: 33, width: 1664, height: 1009) // área útil já sem o gap
        let rightZone = CGRect(x: 1124, y: 33, width: 548, height: 1009)
        let fitted = Geometry.fit(CGSize(width: 574, height: 1009), into: rightZone, within: bounds)
        XCTAssertEqual(fitted.maxX, rightZone.maxX)
        XCTAssertEqual(fitted.minX, 1098)
        XCTAssertLessThanOrEqual(fitted.maxX, bounds.maxX)
    }

    func testFitKeepsOversizedWindowLeftAlignedInLeftAndMiddleZones() {
        let bounds = CGRect(x: 8, y: 33, width: 1664, height: 1009)
        let left = CGRect(x: 8, y: 33, width: 548, height: 1009)
        let middle = CGRect(x: 564, y: 33, width: 552, height: 1009)
        XCTAssertEqual(Geometry.fit(CGSize(width: 600, height: 1009), into: left, within: bounds).minX, 8)
        // Zona central: centro da zona não está na metade direita, então cresce para a direita.
        XCTAssertEqual(Geometry.fit(CGSize(width: 600, height: 1009), into: middle, within: bounds).minX, 564)
    }

    func testFitLeavesWindowThatFitsUntouched() {
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let zone = CGRect(x: 500, y: 400, width: 500, height: 400)
        XCTAssertEqual(Geometry.fit(zone.size, into: zone, within: bounds), zone)
    }

    func testFitPushesTallWindowUpInsideBottomZone() {
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let bottom = CGRect(x: 0, y: 400, width: 1000, height: 400)
        let fitted = Geometry.fit(CGSize(width: 1000, height: 500), into: bottom, within: bounds)
        XCTAssertEqual(fitted.minY, 300)
        XCTAssertEqual(fitted.maxY, bounds.maxY)
    }

    // Ajustes do Sistema: largura fixa de 793 pt numa metade de 828 pt.
    func testFitCentersSmallerFixedSizeWindowInZone() {
        let bounds = CGRect(x: 8, y: 33, width: 1664, height: 1009)
        let rightHalf = CGRect(x: 844, y: 33, width: 828, height: 1009)
        let fitted = Geometry.fit(CGSize(width: 793, height: 600), into: rightHalf, within: bounds)
        XCTAssertEqual(fitted.minX, 862) // 844 + (828 - 793) / 2 = 861.5, arredondado
        XCTAssertEqual(fitted.minY, 238) // 33 + (1009 - 600) / 2 = 237.5, arredondado
    }

    func testFitCentersOnlyOnTheAxisWhereWindowIsSmaller() {
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let zone = CGRect(x: 0, y: 0, width: 500, height: 800)
        let fitted = Geometry.fit(CGSize(width: 400, height: 800), into: zone, within: bounds)
        XCTAssertEqual(fitted.origin, CGPoint(x: 50, y: 0))
    }

    func testFitWindowLargerThanScreenStartsAtScreenOrigin() {
        let bounds = CGRect(x: 10, y: 10, width: 500, height: 500)
        let zone = CGRect(x: 260, y: 10, width: 250, height: 500)
        XCTAssertEqual(Geometry.fit(CGSize(width: 800, height: 500), into: zone, within: bounds).minX, 10)
    }

    func testBestMatchingZone() {
        let zones = Presets.columns(3)
        let windowRect = CGRect(x: 0.35, y: 0.02, width: 0.3, height: 0.95)
        XCTAssertEqual(Geometry.bestMatchingZoneIndex(for: windowRect, in: zones), 1)
    }
}

final class GridTests: XCTestCase {
    func testDragSnapsToCells() {
        let grid = GridSpec(columns: 4, rows: 2)
        let zone = grid.zone(from: CGPoint(x: 0.3, y: 0.1), to: CGPoint(x: 0.6, y: 0.9))
        XCTAssertEqual(zone.rect, CGRect(x: 0.25, y: 0, width: 0.5, height: 1))
    }

    func testReverseDragAndMinimumOneCell() {
        let grid = GridSpec(columns: 10, rows: 10)
        let zone = grid.zone(from: CGPoint(x: 0.55, y: 0.55), to: CGPoint(x: 0.55, y: 0.55))
        XCTAssertEqual(zone.width, 0.1, accuracy: 1e-9)
        XCTAssertEqual(zone.height, 0.1, accuracy: 1e-9)

        let reversed = grid.zone(from: CGPoint(x: 0.9, y: 0.9), to: CGPoint(x: 0.1, y: 0.1))
        XCTAssertEqual(reversed.x, 0.1, accuracy: 1e-9)
        XCTAssertEqual(reversed.width, 0.8, accuracy: 1e-9)
    }

    func testOutOfBoundsDragIsClamped() {
        let grid = GridSpec(columns: 2, rows: 2)
        let zone = grid.zone(from: CGPoint(x: -0.5, y: -0.5), to: CGPoint(x: 1.5, y: 1.5))
        XCTAssertEqual(zone.rect, CGRect(x: 0, y: 0, width: 1, height: 1))
    }
}

final class ModelTests: XCTestCase {
    func testPresetsStayInsideScreen() {
        for preset in Presets.all {
            XCTAssertFalse(preset.zones.isEmpty, preset.name)
            for z in preset.zones {
                XCTAssertGreaterThanOrEqual(z.x, 0, preset.name)
                XCTAssertGreaterThanOrEqual(z.y, 0, preset.name)
                XCTAssertLessThanOrEqual(z.x + z.width, 1 + 1e-9, preset.name)
                XCTAssertLessThanOrEqual(z.y + z.height, 1 + 1e-9, preset.name)
            }
        }
    }

    func testReadingOrder() {
        let layout = Layout(name: "t", zones: Presets.grid(columns: 2, rows: 2).reversed())
        let ordered = layout.orderedZones.map { CGPoint(x: $0.x, y: $0.y) }
        XCTAssertEqual(ordered, [CGPoint(x: 0, y: 0), CGPoint(x: 0.5, y: 0),
                                 CGPoint(x: 0, y: 0.5), CGPoint(x: 0.5, y: 0.5)])
    }

    func testLayoutForScreenFallsBackToDefault() {
        var config = AppConfig.default
        let second = config.layouts[1]
        XCTAssertEqual(config.layout(forScreen: "x")?.id, config.layouts[0].id)
        config.screenAssignments["x"] = second.id
        XCTAssertEqual(config.layout(forScreen: "x")?.id, second.id)
    }

    func testConfigRoundTripsThroughDisk() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("config.json")
        let store = ConfigStore(url: url)
        var config = AppConfig.default
        config.gap = 14
        config.dragModifier = .control
        try store.save(config)
        XCTAssertEqual(store.load(), config)
    }

    func testConfigWithMissingOrUnknownFieldsKeepsLayouts() throws {
        let json = """
        {"layouts":[{"id":"6F1C2D7E-0000-4000-8000-000000000001","name":"Meu","zones":[{"id":"6F1C2D7E-0000-4000-8000-000000000002","x":0,"y":0,"width":0.5,"height":1}]}],
         "dragModifier":"hyper","futureField":true}
        """
        let config = try JSONDecoder().decode(AppConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.layouts.map(\.name), ["Meu"])
        XCTAssertEqual(config.gap, 8)
        XCTAssertEqual(config.dragModifier, .option)
        XCTAssertEqual(config.defaultLayoutID, config.layouts.first?.id)
    }

    func testMissingConfigLoadsDefault() {
        let store = ConfigStore(url: URL(fileURLWithPath: "/nonexistent/\(UUID().uuidString).json"))
        XCTAssertEqual(store.load().layouts.count, Presets.all.count)
    }
}

final class Phase1Tests: XCTestCase {
    func testOverflowToleranceIsTwoPoints() {
        let target = CGRect(x: 0, y: 0, width: 548, height: 1009)
        XCTAssertFalse(Geometry.overflows(CGRect(x: 0, y: 0, width: 550, height: 1009), target: target))
        XCTAssertTrue(Geometry.overflows(CGRect(x: 0, y: 0, width: 574, height: 1009), target: target))
        XCTAssertTrue(Geometry.overflows(CGRect(x: 0, y: 0, width: 548, height: 1012), target: target))
    }

    func testMostCoveredNeighbor() {
        let zones = Presets.columns(3)
        // Safari em Terços z3, invadindo a z2 (índice 1).
        let window = CGRect(x: 0.64, y: 0, width: 0.36, height: 1)
        XCTAssertEqual(Geometry.mostCoveredZoneIndex(by: window, in: zones, excluding: 2), 1)
        XCTAssertNil(Geometry.mostCoveredZoneIndex(by: zones[2].rect, in: zones, excluding: 2))
    }

    func testThumbnailSize() {
        XCTAssertEqual(Geometry.thumbnailSize(aspect: 16.0 / 10.0), CGSize(width: 224, height: 140)) // 160 de altura → limitado
        XCTAssertEqual(Geometry.thumbnailSize(aspect: 32.0 / 9.0), CGSize(width: 256, height: 72))
        XCTAssertEqual(Geometry.thumbnailSize(aspect: 9.0 / 16.0), CGSize(width: 79, height: 140))
    }

    func testSuggestedPreset() {
        XCTAssertEqual(Presets.suggestedPresetID(width: 5120, height: 1415), "ultrawide")
        XCTAssertEqual(Presets.suggestedPresetID(width: 2560, height: 1415), "thirds")
        XCTAssertEqual(Presets.suggestedPresetID(width: 1680, height: 1025), "halves")
        XCTAssertNotNil(Presets.preset(id: "ultrawide"))
    }

    func testNewConfigFieldsDefaultWhenMissing() throws {
        let config = try JSONDecoder().decode(AppConfig.self, from: Data(#"{"layouts":[]}"#.utf8))
        XCTAssertTrue(config.showShortcutHUD)
        XCTAssertFalse(config.hasCompletedOnboarding)
    }
}


final class ReadingOrderTests: XCTestCase {
    func testReadingOrderRowsThenColumns() {
        let topRight = Zone(x: 0.5, y: 0, width: 0.5, height: 0.5)
        let topLeft = Zone(x: 0, y: 0.0005, width: 0.5, height: 0.5) // mesma linha (dentro da tolerância)
        let bottom = Zone(x: 0, y: 0.5, width: 1, height: 0.5)
        let sorted = [bottom, topRight, topLeft].sorted(by: Zone.readingOrder)
        XCTAssertEqual(sorted.map(\.id), [topLeft.id, topRight.id, bottom.id])

        let layout = Layout(name: "x", zones: [bottom, topRight, topLeft])
        XCTAssertEqual(layout.orderedZones.map(\.id), sorted.map(\.id))
    }
}

final class ConfigSafetyTests: XCTestCase {
    private func temporaryStore() -> ConfigStore {
        ConfigStore(url: FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("config.json"))
    }

    private func write(_ json: String, to store: ConfigStore) throws {
        try FileManager.default.createDirectory(at: store.url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data(json.utf8).write(to: store.url)
    }

    private func siblings(of store: ConfigStore) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: store.url.deletingLastPathComponent().path).sorted()
    }

    func testDefaultConfigIsUnchangedBySanitizing() {
        // `AppConfig.default` cria ids novos a cada chamada: compara a mesma instância.
        let config = AppConfig.default
        XCTAssertEqual(config.sanitized(), config)
    }

    func testInvalidZoneIsDroppedWithoutLosingTheLayout() throws {
        let json = """
        {"layouts":[{"id":"6F1C2D7E-0000-4000-8000-000000000001","name":"Meu","zones":[
          {"id":"6F1C2D7E-0000-4000-8000-000000000002","x":0,"y":0,"width":0.5,"height":1},
          {"id":"6F1C2D7E-0000-4000-8000-000000000003","x":0.5,"y":0,"height":1},
          "lixo"]}]}
        """
        let config = try JSONDecoder().decode(AppConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.layouts.count, 1)
        XCTAssertEqual(config.layouts[0].zones.count, 1)
    }

    func testInvalidLayoutAndWrongTypesDoNotLoseTheOthers() throws {
        let json = """
        {"layouts":[{"name":"Sem id","zones":[]},
                    {"id":"6F1C2D7E-0000-4000-8000-000000000001","name":"Meu","zones":[{"id":"6F1C2D7E-0000-4000-8000-000000000002","x":0,"y":0,"width":1,"height":1}]}],
         "gap":"largo","defaultLayoutID":42,
         "screenAssignments":{"a":"6F1C2D7E-0000-4000-8000-000000000001","b":"não é uuid"}}
        """
        let config = try JSONDecoder().decode(AppConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.layouts.map(\.name), ["Meu"])
        XCTAssertEqual(config.gap, 8)
        XCTAssertEqual(config.defaultLayoutID, config.layouts[0].id)
        XCTAssertEqual(Array(config.screenAssignments.keys), ["a"])
    }

    func testSanitizingClampsGapAndZones() {
        let inside = Zone(x: 0.25, y: 0, width: 0.5, height: 1)
        let outside = Zone(x: 3, y: -2, width: 1e300, height: 0)
        let layout = Layout(name: String(repeating: "n", count: 500), zones: [inside, outside, inside])
        var config = AppConfig(layouts: [layout, layout], gap: 1e300)
        config.defaultLayoutID = UUID()

        let safe = config.sanitized()
        XCTAssertEqual(safe.gap, 40)
        XCTAssertEqual(AppConfig(layouts: [layout], gap: -5).sanitized().gap, 0)
        XCTAssertEqual(safe.layouts.count, 1, "ids de layout repetidos são descartados")
        XCTAssertEqual(safe.defaultLayoutID, layout.id)
        XCTAssertEqual(safe.layouts[0].name.count, Layout.maxNameLength)

        let zones = safe.layouts[0].zones
        XCTAssertEqual(zones.count, 2, "ids de zona repetidos são descartados")
        XCTAssertEqual(zones[0], inside)
        for z in zones {
            XCTAssertGreaterThanOrEqual(z.x, 0)
            XCTAssertGreaterThanOrEqual(z.y, 0)
            XCTAssertGreaterThan(z.width, 0)
            XCTAssertGreaterThan(z.height, 0)
            XCTAssertLessThanOrEqual(z.x + z.width, 1 + 1e-9)
            XCTAssertLessThanOrEqual(z.y + z.height, 1 + 1e-9)
        }
    }

    func testSanitizingLimitsZoneCount() {
        let zones = (0..<(Layout.maxZones + 20)).map { _ in Zone(x: 0, y: 0, width: 1, height: 1) }
        XCTAssertEqual(Layout(name: "muitas", zones: zones).sanitized().zones.count, Layout.maxZones)
    }

    func testNonFiniteZoneIsDropped() {
        XCTAssertNil(Zone(x: .nan, y: 0, width: 1, height: 1).sanitized())
        XCTAssertNil(Zone(x: 0, y: 0, width: .infinity, height: 1).sanitized())
    }

    func testUnreadableConfigIsSetAsideInsteadOfOverwritten() throws {
        let store = temporaryStore()
        try write("{ isto não é json", to: store)

        XCTAssertEqual(store.load().layouts.count, Presets.all.count)
        let files = try siblings(of: store)
        XCTAssertEqual(files.count, 1)
        XCTAssertTrue(files[0].hasPrefix("config.invalido-"), files[0])
        let kept = try String(contentsOf: store.url.deletingLastPathComponent().appendingPathComponent(files[0]))
        XCTAssertEqual(kept, "{ isto não é json")

        // A gravação seguinte cria um arquivo novo e não toca na cópia guardada.
        try store.save(.default)
        XCTAssertEqual(try siblings(of: store).count, 2)
    }

    func testSavedConfigIsReadableOnlyByTheUser() throws {
        let store = temporaryStore()
        try store.save(.default)
        func permissions(_ url: URL) throws -> Int? {
            (try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue
        }
        XCTAssertEqual(try permissions(store.url), 0o600)
        XCTAssertEqual(try permissions(store.url.deletingLastPathComponent()), 0o700)
        // Gravar de novo (arquivo novo, por ser atômico) mantém as permissões.
        try store.save(.default)
        XCTAssertEqual(try permissions(store.url), 0o600)
    }

    func testLoadSanitizesValuesFromDisk() throws {
        let store = temporaryStore()
        try write("""
        {"layouts":[{"id":"6F1C2D7E-0000-4000-8000-000000000001","name":"Meu","zones":[{"id":"6F1C2D7E-0000-4000-8000-000000000002","x":5,"y":0,"width":0.5,"height":1}]}],
         "gap":1e300}
        """, to: store)
        let config = store.load()
        XCTAssertEqual(config.gap, 40)
        XCTAssertEqual(config.layouts[0].zones[0].x, 0.5)
        XCTAssertEqual(try siblings(of: store), ["config.json"])
    }
}

final class NativeTilingTests: XCTestCase {
    func testOptionDragConflictsWhenSystemSettingIsOnOrMissing() {
        XCTAssertTrue(NativeTiling.conflicts(dragModifier: .option, macOSMajorVersion: 15, optionAcceleratorSetting: nil))
        XCTAssertTrue(NativeTiling.conflicts(dragModifier: .option, macOSMajorVersion: 27, optionAcceleratorSetting: true))
    }

    func testNoConflictWhenSystemSettingIsOff() {
        XCTAssertFalse(NativeTiling.conflicts(dragModifier: .option, macOSMajorVersion: 27, optionAcceleratorSetting: false))
    }

    func testNoConflictBeforeMacOS15() {
        XCTAssertFalse(NativeTiling.conflicts(dragModifier: .option, macOSMajorVersion: 14, optionAcceleratorSetting: nil))
        XCTAssertFalse(NativeTiling.conflicts(dragModifier: .option, macOSMajorVersion: 13, optionAcceleratorSetting: true))
    }

    func testNoConflictWithOtherDragModifiers() {
        for modifier in DragModifier.allCases where modifier != .option {
            XCTAssertFalse(NativeTiling.conflicts(dragModifier: modifier, macOSMajorVersion: 27, optionAcceleratorSetting: nil))
        }
    }

    func testFreshInstallStartsWithControlOnlyWhenOptionWouldConflict() {
        XCTAssertEqual(NativeTiling.initialDragModifier(macOSMajorVersion: 27, optionAcceleratorSetting: nil), .control)
        XCTAssertEqual(NativeTiling.initialDragModifier(macOSMajorVersion: 15, optionAcceleratorSetting: true), .control)
        XCTAssertEqual(NativeTiling.initialDragModifier(macOSMajorVersion: 27, optionAcceleratorSetting: false), .option)
        XCTAssertEqual(NativeTiling.initialDragModifier(macOSMajorVersion: 13, optionAcceleratorSetting: nil), .option)
    }

    func testDragModifierSymbols() {
        XCTAssertEqual(DragModifier.option.symbol, "⌥")
        XCTAssertEqual(DragModifier.control.symbol, "⌃")
    }
}

final class LatestOperationTests: XCTestCase {
    func testNewOperationReplacesThePreviousOneOfTheSameKey() {
        var operations = LatestOperation<String>()
        let first = operations.begin("safari")
        let second = operations.begin("safari")
        XCTAssertFalse(operations.isCurrent(first, for: "safari"))
        XCTAssertTrue(operations.isCurrent(second, for: "safari"))
    }

    func testOperationsOfOtherKeysAreNotAffected() {
        var operations = LatestOperation<String>()
        let safari = operations.begin("safari")
        let finder = operations.begin("finder")
        operations.cancel("finder")
        XCTAssertTrue(operations.isCurrent(safari, for: "safari"))
        XCTAssertFalse(operations.isCurrent(finder, for: "finder"))
    }

    func testFinishingAnOldOperationKeepsTheNewOne() {
        var operations = LatestOperation<String>()
        let first = operations.begin("safari")
        let second = operations.begin("safari")
        operations.finish(first, for: "safari")
        XCTAssertTrue(operations.isCurrent(second, for: "safari"))
        operations.finish(second, for: "safari")
        XCTAssertFalse(operations.isCurrent(second, for: "safari"))
    }
}

final class ConfigMergeTests: XCTestCase {
    private let zone = Zone(x: 0.2, y: 0.2, width: 0.4, height: 0.4)

    func testWithoutOutsideChangesRevertsExactly() {
        let before = AppConfig.default
        var after = before
        after.layouts.remove(at: 2)
        after.gap = 20
        after.screenAssignments["a"] = after.layouts[0].id
        XCTAssertEqual(after.reverting(from: after, to: before), before)
        XCTAssertEqual(before.reverting(from: before, to: after), after)
    }

    func testKeepsMonitorLayoutChosenOutsideTheEditor() {
        let before = AppConfig.default
        var after = before
        after.layouts[0].zones.append(zone)
        var current = after
        current.screenAssignments["monitor"] = current.layouts[3].id
        current.hasCompletedOnboarding = true

        let undone = current.reverting(from: after, to: before)
        XCTAssertEqual(undone.layouts, before.layouts)
        XCTAssertEqual(undone.screenAssignments["monitor"], current.layouts[3].id)
        XCTAssertTrue(undone.hasCompletedOnboarding)
        XCTAssertEqual(undone.reverting(from: before, to: after), current)
    }

    func testLaterOutsideChangeToTheSameValueWins() {
        let before = AppConfig.default
        var after = before
        after.screenAssignments["monitor"] = before.layouts[1].id
        var current = after
        current.screenAssignments["monitor"] = before.layouts[2].id
        XCTAssertEqual(current.reverting(from: after, to: before), current)
    }

    func testLayoutAddedOutsideSurvivesUndo() {
        let before = AppConfig.default
        var after = before
        let removed = after.layouts.remove(at: 1)
        after.layouts[0].name = "Outro nome"
        var current = after
        let added = Layout(name: "Das boas-vindas", zones: [zone])
        current.layouts.append(added)

        let undone = current.reverting(from: after, to: before)
        XCTAssertEqual(undone.layouts, before.layouts + [added])
        XCTAssertEqual(undone.layouts[1].id, removed.id)
        XCTAssertEqual(undone.reverting(from: before, to: after), current)
    }

    func testUndoingANewLayoutRemovesOnlyThatLayout() {
        let before = AppConfig.default
        var after = before
        after.layouts.append(Layout(name: "Novo layout", zones: []))
        var current = after
        let added = Layout(name: "De fora", zones: [zone])
        current.layouts.append(added)
        XCTAssertEqual(current.reverting(from: after, to: before).layouts, before.layouts + [added])
    }
}
