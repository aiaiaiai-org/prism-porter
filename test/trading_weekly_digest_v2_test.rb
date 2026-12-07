# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "minitest/autorun"
require_relative "../lib/prism_porter"

class TradingWeeklyDigestV2Test < Minitest::Test
  def issue
    { "schema_version" => "prism.trading-weekly-digest.v2", "source" => "okx_public_lead_traders",
      "window" => { "from" => "2026-11-30T14:00:00.000Z", "to" => "2026-12-07T14:00:00.000Z" },
      "cohort" => 28, "unavailable" => 2,
      "best" => [{ "unique_code" => "9FFFBE300C50AE8C", "pnl_ratio" => "0.2169", "pnl_usdt" => "279297.2842",
                   "as_of" => "2026-12-06T16:00:00.000Z" },
                 { "unique_code" => "91CCB52B97C20FA2", "pnl_ratio" => "0.05", "pnl_usdt" => "-12.5",
                   "as_of" => "2026-12-06T16:00:00.000Z" }],
      "active" => [{ "unique_code" => "890590855323813400", "closed_count" => 300, "complete" => false },
                   { "unique_code" => "9FFFBE300C50AE8C", "closed_count" => 55, "complete" => true }],
      "news" => [] }
  end

  def render(payload)
    envelope = PrismPorter::Domain::ArtifactEnvelope.new(
      artifact_kind: "trading.weekly-digest", artifact_id: "test-preview", payload: payload
    )
    PrismPorter::CLI::RENDERERS.fetch("trading.weekly-digest").render(envelope).text
  end

  def test_ranks_by_return_and_shows_activity_as_a_lower_bound
    body = render(issue)
    assert_includes body, "За даними OKX · вибірка: 28 трейдерів"
    assert_includes body, "1. …AE8C · +21.69% · +279297.28 USDT"
    assert_includes body, "2. …0FA2 · +5.00% · −12.50 USDT"
    assert_includes body, "1. …3400 · закрито: 300+"
    assert_includes body, "2. …AE8C · закрито: 55"
    assert_includes body, "Без даних OKX: 2 з 28."
    refute_includes body, "9FFFBE300C50AE8C"
  end

  def test_refuses_an_order_porter_did_not_receive
    swapped = issue.merge("best" => issue["best"].reverse)
    assert_raises(PrismPorter::InvalidArtifact) { render(swapped) }
    swapped = issue.merge("active" => issue["active"].reverse)
    assert_raises(PrismPorter::InvalidArtifact) { render(swapped) }
  end

  def test_refuses_non_positive_returns_future_data_and_bad_counts
    loss = issue.merge("best" => [issue["best"][0].merge("pnl_ratio" => "-0.1")])
    assert_raises(PrismPorter::InvalidArtifact) { render(loss) }
    future = issue.merge("best" => [issue["best"][0].merge("as_of" => "2026-12-08T00:00:00Z")])
    assert_raises(PrismPorter::InvalidArtifact) { render(future) }
    assert_raises(PrismPorter::InvalidArtifact) { render(issue.merge("unavailable" => 29)) }
    assert_raises(PrismPorter::InvalidArtifact) { render(issue.merge("source" => "okx_public_closed_swap_positions")) }
  end

  def test_says_so_when_nothing_qualifies
    body = render(issue.merge("best" => [], "active" => [], "unavailable" => 0))
    assert_includes body, "Немає трейдерів з додатною дохідністю."
    assert_includes body, "Закритих позицій у вибірці не було."
    refute_includes body, "Без даних"
  end
end
