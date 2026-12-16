import WebKit
import XCTest
@testable import EE2OnGeForceNOW

/// Exercise the wrapper's actual scripts in a detached web view. No EE2 instance,
/// network access, clipboard, keyboard events or windows are needed.
@MainActor
final class EE2ClientTests: XCTestCase {
    func testRuneFilterKeepsDamageRangeAndUsesEE2TradeValue() async throws {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 460, height: 800))
        let result = try await web.callAsyncJavaScript(#"""
            document.body.innerHTML = '<div id="app"><div id="overlay-window">' +
                '<textarea rows="1" placeholder="item"></textarea><div id="price-window"><form></form></div></div></div>';
            const paste = async item => { \#(EE2Window.paste) };
            const rawText = 'Rarity: Rare\nFate Hoof\nPrimal Talisman\n--------\nAdds 6 to 10 Cold Damage (rune)\n';
            const ref = 'Adds # to # Cold Damage';
            const id = 'rune.stat_1037193709';
            const sources = [{stat: {translation: {string: ref}}, contributes: {value: 8}}];
            const cold = {type: 'rune', stat: {ref, better: 1, trade: {ids: {rune: [id]}}}, sources};
            const dps = {tag: 'property', tradeId: ['item.total_dps'], roll: {value: 77}, disabled: false};
            const stats = [dps];
            const props = {stats, item: {rawText, statsByType: [
                cold, {...cold, type: 'explicit'}, {...cold, stat: {ref, trade: {ids: {}}}}
            ]}};
            document.getElementById('app')._vnode = {component: {subTree: {children: [
                {component: {type: {name: 'FiltersBlock'}, props}}
            ]}}};
            await paste(rawText);
            const rune = stats[1];
            const checks = [stats.length === 2, stats[0] === dps && !dps.disabled && dps.roll.value === 77,
                rune?.tag === 'rune' && rune.disabled, rune?.tradeId[0] === id,
                rune?.text === 'Adds 6 to 10 Cold Damage', rune?.roll.min === 8, rune?.sources === sources];
            if (rune) rune.disabled = false;
            await paste(rawText);
            checks.push(stats.length === 2 && stats[1] === rune && !rune.disabled);
            return checks;
            """#, arguments: [:], contentWorld: .page)
        XCTAssertEqual(result as? [Bool], Array(repeating: true, count: 8))
    }

    func testRuneFiltersWaitForTheCurrentItemOnly() async throws {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 460, height: 800))
        let result = try await web.callAsyncJavaScript(#"""
            document.body.innerHTML = '<div id="app"><div id="overlay-window">' +
                '<textarea rows="1" placeholder="item"></textarea><div id="price-window">Loading leagues…</div></div></div>';
            const paste = async item => { \#(EE2Window.paste) };
            const panel = document.getElementById('price-window');
            const rawText = 'Rarity: Rare\nShrine Sceptre\n--------\n15% increased Spirit (rune)\n';
            const ref = '#% increased Spirit';
            const sources = [{stat: {translation: {string: ref}}, contributes: {value: 15}}];
            const stat = {ref, trade: {ids: {rune: ['rune.stat_3984865854']}}};
            const stats = [];
            const props = {stats, item: {rawText, statsByType: [{type: 'rune', stat, sources}]}};
            await paste(rawText);
            await paste('Rarity: Rare\nStorm Loop\nGold Ring');
            document.getElementById('app')._vnode = {component: {type: {name: 'FiltersBlock'}, props}};
            panel.innerHTML = '<form></form>';
            await Promise.resolve();
            const counts = [stats.length];
            await paste(rawText.replace('Shrine', 'Other'));
            counts.push(stats.length);
            panel.textContent = 'Loading leagues…';
            await paste(rawText);
            counts.push(stats.length);
            panel.innerHTML = '<form></form>';
            await Promise.resolve();
            counts.push(stats.length);
            return counts;
            """#, arguments: [:], contentWorld: .page)
        XCTAssertEqual(result as? [Int], [0, 0, 0, 1])
    }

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
