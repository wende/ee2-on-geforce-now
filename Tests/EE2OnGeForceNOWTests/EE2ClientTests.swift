import WebKit
import XCTest
@testable import EE2OnGeForceNOW

/// Exercise the wrapper's actual scripts in a detached web view. No EE2 instance,
/// network access, clipboard, keyboard events or windows are needed.
@MainActor
final class EE2ClientTests: XCTestCase {
    func testOverviewSkipsIncompletePricesWithoutChangingTradeResults() async throws {
        let web = WKWebView()
        let result = try await web.callAsyncJavaScript("""
            const overview = '/proxy/api.exiledexchange2.dev/proxy/standard/overviewData.json';
            const trade = '/proxy/www.pathofexile.com/api/trade2/fetch/example';
            const valid = {name: 'Regal Orb', primaryValue: 0.1, sparkline: {data: [0, 1]}};
            const feed = {itemOverviews: [{type: 'Currency', lines: [
                {name: 'Exalted Orb', primaryValue: null},
                {name: 'Missing trend', primaryValue: 1},
                valid
            ]}]};
            let reply = Response.json(feed);
            window.fetch = async () => reply;
            \(EE2Window.priceFeed)
            const filtered = await (await fetch(overview)).json();
            const answer = [JSON.stringify(filtered.itemOverviews[0].lines) === JSON.stringify([valid]),
                            await fetch(trade) === reply];
            reply = Response.json({itemOverviews: [{lines: [valid]}]});
            answer.push(await fetch(overview) === reply);
            reply = new Response('unavailable', {status: 503});
            answer.push(await fetch(overview) === reply);
            reply = new Response('invalid');
            answer.push(await fetch(overview) === reply);
            return answer;
            """, arguments: [:], contentWorld: .page)
        XCTAssertEqual(result as? [Bool], [true, true, true, true, true])
    }

    func testOnlyRevealHiddenFiltersForEmptyUniqueList() async throws {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 460, height: 800))
        let result = try await web.callAsyncJavaScript("""
            document.body.innerHTML = '<div id="overlay-window"><textarea rows="1" placeholder="item"></textarea>' +
                '<div id="price-window"><form></form><button><i class="fa-toggle-off"></i>Hidden</button></div></div>';
            let clicks = 0;
            const button = document.querySelector('button');
            button.onclick = () => clicks++;
            const paste = async item => { \(EE2Window.paste) };
            const unique = 'Item Class: Amulets\\nRarity: Unique\\nStone of Lazhwar\\nLapis Amulet';
            const form = document.querySelector('form');
            form.textContent = 'No relevant stats were found';
            await paste(unique);
            const counts = [clicks];
            await paste('Rarity: Rare\\nStorm Loop\\nGold Ring');
            button.firstChild.className = 'fa-toggle-on';
            await paste(unique);
            button.firstChild.className = 'fa-toggle-off';
            form.textContent = '19% increased Cast Speed';
            await paste(unique);
            counts.push(clicks);
            return counts;
            """, arguments: [:], contentWorld: .page)
        XCTAssertEqual(result as? [Int], [1, 1])
    }
}
