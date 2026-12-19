# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "test_helper"
require "stringio"

# A page of a lead trader's closed trades through the worker, the way Hub calls it.
class TradingTraderTradesTest < Minitest::Test
  TRADER = "CEB867A1A00B6682".freeze
  KIND = "trading.trader-trades".freeze

  def trade(id, closed, **overrides)
    {
      "sub_position_id" => id.to_s, "instrument" => "MU-USDT-SWAP", "side" => "long",
      "stake" => { "leverage" => "20.0", "margin" => "39.66", "size" => "1.0", "open_price" => "793.22" },
      "close_price" => "802.23", "exchange_opened_at" => "2026-12-17T23:37:00.000Z", "exchange_closed_at" => closed,
      "held_seconds" => nil, "trader_return" => "0.011359", "trader_return_levered" => "0.22718",
      "follower_return" => "0.019", "follower_unmeasured_reason" => nil
    }.merge(overrides.transform_keys(&:to_s))
  end

  def unmeasured_short
    trade(5, "2026-12-16T09:05:00.000Z", side: "short", follower_return: nil, follower_unmeasured_reason: "late_exit",
                                         trader_return: "-0.004", trader_return_levered: "-0.08")
  end

  EMPTY_SUMMARY = { "trades_closed" => 0, "trades_measured" => 0, "wins" => 0, "losses" => 0, "hit_rate" => nil,
                    "average_return" => nil, "total_return" => nil, "trader_average_return" => nil }.freeze
  NO_FILTER = { "instrument" => nil, "side" => nil, "since" => nil }.freeze

  def page(**overrides)
    {
      "schema_version" => "trading-lab.trader-trades.v1", "venue" => "OKX", "trader_code" => TRADER,
      "filter" => { "instrument" => "MU", "side" => "long", "since" => "30d" },
      "observed_at" => "2026-12-19T11:30:00.000000Z",
      "summary" => { "trades_closed" => 25, "trades_measured" => 25, "wins" => 19, "losses" => 6, "hit_rate" => "0.76",
                     "average_return" => "0.0256", "total_return" => "0.64", "trader_average_return" => "0.011" },
      "trades" => [trade(7, "2026-12-18T20:23:00.000Z"), unmeasured_short],
      "next_before" => "1797656700000000-5"
    }.merge(overrides)
  end

  def render(payload)
    request = {
      "schema_version" => "prism-porter.request.v1",
      "artifact" => { "artifact_kind" => KIND, "artifact_id" => "artifact-1", "payload" => payload },
      "routes" => [{ "artifact_kind" => KIND,
                     "logical_context" => { "workspace" => "preview", "channel" => "market.trader-watch" } }]
    }
    output = StringIO.new
    errors = StringIO.new
    status = PrismPorter::CLI.run(input: StringIO.new(JSON.generate(request)), output: output, errors: errors)
    return JSON.parse(errors.string) unless status.zero?

    JSON.parse(output.string).fetch("chunks").map { |chunk| chunk.fetch("text") }.join
  end

  def test_a_page_lists_trades_newest_first_under_the_summary_of_the_filter
    assert_equal <<~TEXT.chomp, render(page)
      📋 Угоди · трейдер …6682 · MU · LONG · 30 днів
      25 угод · оцінено 25/25 · прибуткові симуляції 76% · підписник +2.56%/угоду · трейдер (зіставні) +1.10%/угоду

      18.12 20:23 · 🟢 LONG MU · 20× · 793.22 → 802.23 · +1.14% (≈ +22.72% на маржу до комісій) · підписник +1.90%
      16.12 09:05 · 🔴 SHORT MU · 20× · 793.22 → 802.23 · -0.40% (≈ -8.00% на маржу до комісій) · підписник не оцінено

      Далі старіші угоди.
    TEXT
  end

  def test_an_empty_page_says_so_and_a_last_page_does_not_promise_more
    text = render(page("filter" => NO_FILTER, "trades" => [], "next_before" => nil, "summary" => EMPTY_SUMMARY))
    assert_equal "📋 Угоди · трейдер …6682\n0 угод · оцінено 0/0\n\nУгод за цим фільтром немає.", text
  end

  def test_porter_refuses_a_page_it_would_have_to_reorder_rather_than_sort_it
    oldest_first = page("trades" => page["trades"].reverse)
    assert_equal({ "error" => "InvalidArtifact" }, render(oldest_first))
  end

  def test_a_page_the_card_cannot_trust_fails_closed
    [page("trades" => Array.new(21) { trade(1, "2026-12-18T20:23:00.000Z") }),
     page("filter" => { "instrument" => "MU", "side" => "up", "since" => nil }),
     page("filter" => { "instrument" => nil, "side" => nil, "since" => "1y" }),
     page("next_before" => "soon"),
     page("trades" => [trade(1, "2026-12-18T20:23:00.000Z", follower_unmeasured_reason: "late_exit")]),
     page("summary" => page["summary"].merge("trades_measured" => 26)),
     page("extra" => 1)].each do |payload|
      assert_equal({ "error" => "InvalidArtifact" }, render(payload))
    end
  end
end
