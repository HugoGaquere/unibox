import XCTest
@testable import Unibox

final class UnitTests: XCTestCase {
    func testDetectsNetworkFromBridgedContactsAndBots() {
        XCTAssertEqual(Network.detect(userIds: ["@me:example.org", "@whatsapp_123:example.org"]), .whatsapp)
        XCTAssertEqual(Network.detect(userIds: ["@instagrambot:example.org"]), .instagram)
        XCTAssertEqual(Network.detect(userIds: ["@messenger_42:example.org"]), .messenger)
    }

    func testOrdinaryUsersAreNotMistakenForBridges() {
        XCTAssertEqual(Network.detect(userIds: []), .matrix)
        XCTAssertEqual(Network.detect(userIds: ["@signalman:example.org", "@bob:whatsapp_.org"]), .matrix)
    }

    func testListChanges() {
        var list = [1, 2, 3]
        let steps: [(ListChange<Int>, [Int])] = [
            (.append([4, 5]), [1, 2, 3, 4, 5]),
            (.pushFront(0), [0, 1, 2, 3, 4, 5]),
            (.set(1, 9), [0, 9, 2, 3, 4, 5]),
            (.remove(0), [9, 2, 3, 4, 5]),
            (.insert(5, 6), [9, 2, 3, 4, 5, 6]),
            (.truncate(3), [9, 2, 3]),
            (.popFront, [2, 3]),
            (.popBack, [2]),
            (.pushBack(7), [2, 7]),
            (.remove(5), [2, 7]),
            (.reset([8]), [8]),
            (.clear, []),
            (.popFront, []),
        ]
        for (change, expected) in steps {
            list.apply(change)
            XCTAssertEqual(list, expected)
        }
    }
}
