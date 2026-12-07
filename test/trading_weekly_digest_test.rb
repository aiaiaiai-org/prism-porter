# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "minitest/autorun"
require_relative "../lib/prism_porter"

class TradingWeeklyDigestTest < Minitest::Test
  def issue
    { "schema_version" => "prism.trading-weekly-digest.v1", "source" => "okx_public_closed_swap_positions",
      "window" => { "from" => "2026-12-01T00:00:00.000Z", "to" => "2026-12-08T00:00:00.000Z" }, "candidates" => 2,
      "traders" => [{ "unique_code" => "123456789012ABCD", "closed_count" => 5, "pnl_usdt" => "100.22" }],
      "omitted_traders" => [{ "unique_code" => "123456789012DEFA", "reason" => "partial_history" }],
      "news" => [{ "title" => "Новина", "url" => "https://example.org/news", "published_at" => "2026-12-07T00:00:00Z" }] }
  end

  def render(payload)
    envelope = PrismPorter::Domain::ArtifactEnvelope.new(
      artifact_kind: "trading.weekly-digest", artifact_id: "test-preview", payload: payload
    )
    PrismPorter::CLI::RENDERERS.fetch("trading.weekly-digest").render(envelope).text
  end

  def test_keeps_realized_result_and_source_plain
    body = render(issue)
    assert_includes body, "…ABCD · +100.22 USDT · закрито: 5"
    assert_includes body, "1 з 2"
    assert_includes body, "https://example.org/news"
    refute_includes body, "123456789012ABCD"
  end

  def test_refuses_incompatible_schema_or_source
    assert_raises(PrismPorter::InvalidArtifact) { render(issue.merge("schema_version" => "legacy")) }
    payload = issue
    payload["news"][0]["url"] = "http://example.org"
    assert_raises(PrismPorter::InvalidArtifact) { render(payload) }
  end

  def test_no_fake_rank_or_news
    body = render(issue.merge("traders" => [], "news" => []))
    assert_includes body, "Немає підтверджених додатних"
    refute_includes body, "Новини"
  end
end
