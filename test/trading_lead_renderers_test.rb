# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "test_helper"
require "stringio"

# The three Trading Lab lead cards through the worker, the way Hub calls it.
class TradingLeadRenderersTest < Minitest::Test
  TRADER = "CEB867A1A00B6682".freeze
  RECORD = {
    "verdict" => "rarely_misses", "trades_measured" => 34, "min_trades" => 20, "hit_rate" => "0.7353",
    "hit_rate_lower_bound" => "0.5801", "average_return" => "0.008"
  }.freeze
  STAKE = { "leverage" => "10.0", "margin" => "20.0", "size" => "2.0", "open_price" => "100.0" }.freeze

  def opening_v2(**overrides)
    {
      "schema_version" => "trading-lab.lead-opening.v2", "venue" => "OKX", "trader_code" => TRADER,
      "instrument" => "BTC-USDT-SWAP", "side" => "long", "exchange_opened_at" => "2026-11-30T12:00:20.000000Z",
      "observed_at" => "2026-11-30T12:00:30.000000Z", "detection_lag_seconds" => "10.000",
      "stake" => STAKE,
      "quote" => { "status" => "fresh", "last" => "101.0", "bid" => "101.0", "ask" => "102.0", "entry_price" => "102.0",
                   "entry_slippage_bps" => "200.0", "exchange_updated_at" => "2026-11-30T12:00:29.000000Z",
                   "fetched_at" => "2026-11-30T12:00:30.000000Z" },
      "trader_record" => RECORD
    }.merge(overrides)
  end

  def close_v1(**overrides)
    {
      "schema_version" => "trading-lab.lead-close.v1", "venue" => "OKX", "trader_code" => TRADER,
      "instrument" => "BTC-USDT-SWAP", "side" => "long", "stake" => STAKE, "close_price" => "112.0",
      "exchange_opened_at" => "2026-11-30T12:00:20.000Z", "exchange_closed_at" => "2026-11-30T12:01:25.000Z",
      "observed_at" => "2026-11-30T12:01:30.000000Z", "held_seconds" => "65", "trader_return" => "0.12",
      "trader_return_levered" => "1.2", "follower_return" => "0.175471", "follower_unmeasured_reason" => nil,
      "trader_record" => RECORD
    }.merge(overrides)
  end

  def streak_v1(**overrides)
    {
      "schema_version" => "trading-lab.lead-loss-streak.v1", "venue" => "OKX", "trader_code" => TRADER, "losses" => 3,
      "last_closed_at" => "2026-11-30T12:01:25.000Z", "pnl_ratios" => %w[-0.2 -0.1 -0.3],
      "observed_at" => "2026-11-30T12:01:30.000000Z", "trader_record" => RECORD
    }.merge(overrides)
  end

  AVATAR = "https://static.okx.com/cdn/okex/users/headimages/20261205/a7c73d4897cd4e3883aa3049815b8f19".freeze

  def chunks_of(kind, payload)
    request = {
      "schema_version" => "prism-porter.request.v1",
      "artifact" => { "artifact_kind" => kind, "artifact_id" => "artifact-1", "payload" => payload },
      "routes" => [{ "artifact_kind" => kind,
                     "logical_context" => { "workspace" => "preview", "channel" => "market.trader-watch" } }]
    }
    output = StringIO.new
    PrismPorter::CLI.run(input: StringIO.new(JSON.generate(request)), output: output, errors: StringIO.new)
    JSON.parse(output.string).fetch("chunks")
  end

  def entity(name: "Sky Trader", avatar: AVATAR, **overrides)
    { "id" => "7", "name" => name, "avatar" => avatar, "identities" => [{ "venue" => "okx", "code" => TRADER }] }
      .merge(overrides.transform_keys(&:to_s))
  end

  def test_a_name_and_a_picture_give_each_card_the_name_with_the_short_code_and_a_preview
    [["trading.lead-opening", opening_v2], ["trading.lead-close", close_v1],
     ["trading.lead-loss-streak", streak_v1]].each do |kind, payload|
      chunks = chunks_of(kind, payload.merge("trader" => entity))
      assert_equal 1, chunks.size
      assert_includes chunks.first.fetch("text"), "Sky Trader (…#{TRADER[-4..]})", kind
      assert_equal AVATAR, chunks.first.fetch("preview_url"), kind
      plain = chunks_of(kind, payload).first
      refute plain.key?("preview_url"), "a card without a picture keeps the old chunk shape"
    end
  end

  def test_a_name_without_a_picture_and_a_picture_without_a_name_are_both_fine
    named = chunks_of("trading.lead-close", close_v1("trader" => entity(name: "Sky", avatar: nil))).first
    assert_includes named.fetch("text"), "OKX · трейдер Sky (…#{TRADER[-4..]})"
    refute named.key?("preview_url")
    pictured = chunks_of("trading.lead-close", close_v1("trader" => entity(name: nil))).first
    assert_includes pictured.fetch("text"), "OKX · трейдер …#{TRADER[-4..]}"
    assert_equal AVATAR, pictured.fetch("preview_url")
  end

  def test_a_name_or_a_picture_the_card_cannot_trust_fails_closed
    ["http://static.okx.com/a", "https://evil.example.com/a", "https://static.okx.com/a b",
     "https://static.okx.com/../x?y", 7].each do |bad|
      assert_invalid("trading.lead-close", close_v1("trader" => entity(avatar: bad)))
    end
    ["", "  ", "a\nb", "x" * 65, 7].each do |bad|
      assert_invalid("trading.lead-loss-streak", streak_v1("trader" => entity(name: bad)))
      assert_invalid("trading.lead-loss-streak", streak_v1("owner_label" => bad))
    end
    [entity(id: "0"), entity(id: 7), entity(identities: []),
     entity(identities: [{ "venue" => "OKX", "code" => TRADER }]),
     entity.merge("note" => "x"), entity.except("avatar"), "Sky"].each do |bad|
      assert_invalid("trading.lead-close", close_v1("trader" => bad))
    end
    assert_invalid("trading.lead-close", close_v1("trader_name" => "Sky")) # the loose fields are gone
  end

  POST = "trading.lead-close-post".freeze

  def test_a_close_becomes_one_public_post_that_says_it_is_a_simulation
    chunks = chunks_of(POST, close_v1("trader" => entity, "owner_label" => "Мій"))
    assert_equal 1, chunks.size
    refute chunks.first.key?("preview_url")
    assert_equal <<~TEXT.chomp, chunks.first.fetch("text")
      LONG BTC · ✅
      +17.55% · симуляція підписника, без плеча, після комісій
      Ціна трейдера: 100 → 112
      Утримання 1 хв 5 с · закрито 2026-11-30 12:01 UTC

      Trading Lab · паперове спостереження за угодою лід-трейдера OKX, не реальна угода автора.
      Один вибраний кейс: не статистика, не обіцянка доходу й не порада.
    TEXT
  end

  def test_the_longest_post_fits_a_threads_post
    long = "9" * 15 + "." + "9" * 12
    payload = close_v1("instrument" => "#{'A' * 20}-#{'B' * 10}-SWAP", "stake" => STAKE.merge("open_price" => long),
                       "close_price" => long, "follower_return" => "999999999.999999999999",
                       "exchange_opened_at" => "2016-11-30T12:00:20.000Z", "held_seconds" => "315532865")
    assert_operator chunks_of(POST, payload).first.fetch("text").length, :<=, 500
  end

  def test_a_post_without_a_measured_result_or_with_a_malformed_extra_is_refused
    assert_invalid(POST, close_v1("follower_return" => nil, "follower_unmeasured_reason" => "no_exit_quote"))
    assert_invalid(POST, close_v1("trader_code" => "x"))
    assert_invalid(POST, close_v1("owner_label" => "a\nb"))
    assert_invalid(POST, close_v1("trader" => entity(avatar: "https://evil.example.com/a")))
  end

  def test_the_owners_own_name_for_the_trader_comes_before_the_entitys
    text = chunks_of("trading.lead-close", close_v1("trader" => entity, "owner_label" => "Мій")).first.fetch("text")
    assert_includes text, "OKX · трейдер Мій (…#{TRADER[-4..]})"
    text = chunks_of("trading.lead-close", close_v1("owner_label" => "Мій")).first.fetch("text")
    assert_includes text, "OKX · трейдер Мій (…#{TRADER[-4..]})", "an owner's name needs no entity"
  end

  def render(kind, payload)
    request = {
      "schema_version" => "prism-porter.request.v1",
      "artifact" => { "artifact_kind" => kind, "artifact_id" => "artifact-1", "payload" => payload },
      "routes" => [{ "artifact_kind" => kind,
                     "logical_context" => { "workspace" => "preview", "channel" => "market.trader-watch" } }]
    }
    output = StringIO.new
    errors = StringIO.new
    status = PrismPorter::CLI.run(input: StringIO.new(JSON.generate(request)), output: output, errors: errors)
    [status, if status.zero?
               JSON.parse(output.string).fetch("chunks").map do |chunk|
                 chunk.fetch("text")
               end.join
             end, errors.string]
  end

  def assert_invalid(kind, payload)
    status, text, errors = render(kind, payload)
    assert_equal [1, nil, "InvalidArtifact"], [status, text, JSON.parse(errors).fetch("error")]
  end

  def test_opening_v2_is_one_short_card_with_the_stake_the_entry_a_follower_could_have_had_and_the_record
    status, text, = render("trading.lead-opening", opening_v2)
    assert_equal 0, status
    assert_equal <<~TEXT.chomp, text
      🟢 LONG BTC · 10×
      Маржа трейдера: 20 USDT
      Вхід 100 → 102 на сигналі · на 2% гірше · сигнал через 10 с
      Прибуткові симуляції: 74% · 34 угоди · +0.80%/угоду
      OKX · трейдер …#{TRADER[-4..]}
    TEXT
    assert_operator text.lines.size, :<=, 5
    assert_includes text, "Маржа трейдера", "the stake is the trader's, not a suggestion"
    refute_includes text, "паперове спостереження"
    refute_includes text, "не порада"
  end

  def test_opening_v2_says_so_when_the_quote_is_not_there_and_keeps_hidden_stake_parts_out
    quote = { "status" => "missing", "last" => nil, "bid" => nil, "ask" => nil, "entry_price" => nil,
              "entry_slippage_bps" => nil, "exchange_updated_at" => nil, "fetched_at" => nil }
    stake = { "leverage" => "5.0", "margin" => nil, "size" => nil, "open_price" => nil }
    text = render("trading.lead-opening",
                  opening_v2("quote" => quote, "stake" => stake,
                             "trader_record" => RECORD.merge("verdict" => "insufficient_data")))[1]
    assert_includes text, "🟢 LONG BTC · 5×\n"
    assert_includes text, "Вхід трейдера не показано · котирування на сигналі немає · сигнал через 10 с"
    assert_includes text, "⏳ 34/20 угод · мало даних"
    hidden = opening_v2("stake" => { "leverage" => nil, "margin" => nil, "size" => nil, "open_price" => nil })
    assert_equal "🟢 LONG BTC", render("trading.lead-opening", hidden)[1].lines.first.chomp
  end

  def test_slippage_reads_better_worse_or_equal
    [["-35.5", "на 0.36% краще"], ["0.0", "· як у трейдера"], ["12.25", "на 0.12% гірше"]].each do |bps, words|
      quote = opening_v2.fetch("quote").merge("entry_slippage_bps" => bps)
      assert_includes render("trading.lead-opening", opening_v2("quote" => quote))[1], words
    end
  end

  def test_the_original_v1_opening_still_renders_and_v2_fields_cannot_ride_on_v1
    v1 = opening_v2("schema_version" => "trading-lab.lead-opening.v1").slice(*PrismPorter::Rendering::TradingLeadOpeningRenderer::KEYS)
    status, text, = render("trading.lead-opening", v1)
    assert_equal 0, status
    refute_includes text, "Ставка трейдера"
    assert_invalid("trading.lead-opening", opening_v2("schema_version" => "trading-lab.lead-opening.v1"))
  end

  def test_opening_v2_fails_closed
    assert_invalid("trading.lead-opening", opening_v2("owner_ref" => "private"))
    assert_invalid("trading.lead-opening", opening_v2("detection_lag_seconds" => "40.000"))
    assert_invalid("trading.lead-opening", opening_v2("stake" => { "leverage" => "10.0" }))
    assert_invalid("trading.lead-opening",
                   opening_v2("stake" => { "leverage" => "x", "margin" => nil, "size" => nil, "open_price" => nil }))
    assert_invalid("trading.lead-opening", opening_v2("trader_record" => RECORD.merge("verdict" => "buy_now")))
    assert_invalid("trading.lead-opening", opening_v2("trader_record" => RECORD.merge("extra" => 1)))
    %w[status entry_price].each do |key|
      assert_invalid("trading.lead-opening", opening_v2("quote" => opening_v2.fetch("quote").merge(key => "bogus")))
    end
    stale = opening_v2.fetch("quote").merge("status" => "stale")
    assert_invalid("trading.lead-opening", opening_v2("quote" => stale))
    assert_invalid("trading.lead-opening",
                   opening_v2("quote" => opening_v2.fetch("quote").merge("fetched_at" => "yesterday")))
  end

  def test_close_is_one_short_card_with_both_results_and_how_long_the_trade_lasted
    status, text, = render("trading.lead-close", close_v1)
    assert_equal 0, status
    assert_equal <<~TEXT.chomp, text
      🔀 LONG BTC · 10× · трейдер закрив · ✅
      Вхід 100 → вихід 112
      Зміна ціни BTC: +12.00%
      Результат позиції: +12.00% без плеча
      Результат на маржу: ≈ +120.00% до комісій
      Комісії трейдера: даних немає
      Симуляція підписника: +17.55% без плеча після комісій
      Утримання 1 хв 5 с · закрито 2026-11-30 12:01 UTC
      Прибуткові симуляції: 74% · 34 угоди · +0.80%/угоду
      OKX · трейдер …#{TRADER[-4..]}
    TEXT
    # Three different results, each named for what it is.
    assert_match(/Результат позиції: \+12\.00% без плеча/, text, "the trader's unlevered price return")
    assert_match(/Результат на маржу: ≈ \+120\.00% до комісій/, text, "an estimate on the margin, marked as one")
    assert_match(/Симуляція підписника: \+17\.55% без плеча після комісій/, text)
    assert_match(/закрито \d{4}-\d{2}-\d{2} \d{2}:\d{2} UTC/, text, "a late close keeps its date")
  end

  def test_close_names_why_the_follower_has_no_result_and_a_loss_keeps_its_sign
    unmeasured = close_v1("follower_return" => nil, "follower_unmeasured_reason" => "not_seen_opening",
                          "trader_return" => "-0.05", "trader_return_levered" => "-0.5", "held_seconds" => nil,
                          "exchange_opened_at" => nil, "close_price" => "95.0")
    text = render("trading.lead-close", unmeasured)[1]
    assert_includes text, "Підписник: не оцінено · позиція вже була відкрита, коли Trading Lab почав стежити"
    assert_includes text, "Результат позиції: -5.00% без плеча\nРезультат на маржу: ≈ -50.00% до комісій"
    assert_includes text.lines.first, "🔀 LONG BTC · 10× · трейдер закрив · ❌"
    assert_includes text, "Комісії трейдера: даних немає"
    assert_includes text, "Закрито 2026-11-30 12:01:25 UTC"
    refute_includes text, "Утримання"
  end

  def test_a_trade_the_lab_saw_too_late_says_so_instead_of_being_refused
    { "late_entry" => "відкриття", "late_exit" => "закриття" }.each do |reason, what|
      status, text = render("trading.lead-close",
                            close_v1("follower_return" => nil, "follower_unmeasured_reason" => reason))
      assert_equal 0, status
      assert_includes text, "Підписник: не оцінено · Trading Lab побачив #{what} надто пізно, щоб повторити його"
    end
  end

  def test_short_price_direction_is_independent_of_position_return
    [["95.0", "0.05", "-5.00%", "+5.00%"], ["105.0", "-0.05", "+5.00%", "-5.00%"],
     ["100.0", "0", "0.00%", "0.00%"]].each do |price, result, movement, position|
      text = render("trading.lead-close", close_v1("side" => "short", "close_price" => price,
                                                   "trader_return" => result, "trader_return_levered" => nil))[1]
      assert_includes text, "Зміна ціни BTC: #{movement}"
      assert_includes text, "Результат позиції: #{position} без плеча"
      outcome = case Rational(result) <=> 0
                when 1 then "✅"
                when -1 then "❌"
                end
      if outcome
        assert_includes text.lines.first, outcome
      else
        refute_match(/[✅❌]/, text.lines.first)
      end
      refute_includes text, "Результат на маржу:"
    end
  end

  def test_missing_close_price_is_not_a_zero_price_change
    text = render("trading.lead-close", close_v1("close_price" => nil, "trader_return" => nil,
                                                 "trader_return_levered" => nil))[1]
    assert_includes text, "Зміна ціни BTC: не обчислено"
    assert_includes text, "Результат позиції: не обчислено"
    refute_match(/[✅❌]/, text.lines.first)
  end

  def test_a_zero_entry_price_is_not_a_price_change
    stake = close_v1["stake"].merge("open_price" => "0")
    status, text = render("trading.lead-close", close_v1("stake" => stake))
    assert_equal 0, status
    assert_includes text, "Зміна ціни BTC: не обчислено"
    assert_includes text, "Вхід 0 → вихід 112"
  end

  def close_v2(delivered = "104.0", **overrides)
    delivery = delivered && { "mark_price" => delivered, "observed_at" => "2026-11-30T12:00:40.000000Z" }
    close_v1("schema_version" => "trading-lab.lead-close.v2", "at_delivery" => delivery, **overrides)
  end

  def test_close_v2_shows_the_price_path_from_entry_through_delivery_to_exit
    status, text, = render("trading.lead-close", close_v2)
    assert_equal 0, status
    assert_includes text, "Вхід 100 → при доставці 104 🔝 → вихід 112 🔝\nЗміна ціни BTC: +12.00%"
    assert_includes render("trading.lead-close", close_v2(nil))[1], "Вхід 100 → вихід 112 🔝",
                    "an owner never told of the opening sees entry to exit"
  end

  def test_close_v2_marks_each_step_for_the_trader_and_a_short_wins_on_a_fall
    {
      %w[long 99.5 98.0 -0.02] => "при доставці 99.5 ⬇️ → вихід 98 ⏬",
      %w[long 100.05 100.0 0] => "при доставці 100.05 ↕️ → вихід 100 ↕️\n",
      %w[short 97.0 99.0 0.01] => "при доставці 97 🔝 → вихід 99 ⏬"
    }.each do |(side, delivered, price, result), path|
      payload = close_v2(delivered, "side" => side, "close_price" => price,
                                    "trader_return" => result, "trader_return_levered" => nil)
      text = render("trading.lead-close", payload)[1]
      assert_includes text, path
    end
  end

  def test_close_v2_fails_closed
    assert_invalid("trading.lead-close", close_v2("104.0").except("at_delivery"))
    assert_invalid("trading.lead-close", close_v2("-1"))
    assert_invalid("trading.lead-close", close_v2("104.0", "at_delivery" => { "mark_price" => "104.0" }))
    assert_invalid("trading.lead-close", close_v1("at_delivery" => nil))
  end

  def test_close_fails_closed
    assert_invalid("trading.lead-close", close_v1("follower_return" => nil))
    assert_invalid("trading.lead-close", close_v1("follower_unmeasured_reason" => "no_entry_quote"))
    assert_invalid("trading.lead-close",
                   close_v1("follower_return" => nil, "follower_unmeasured_reason" => "cosmic_rays"))
    assert_invalid("trading.lead-close", close_v1("held_seconds" => "600"))
    assert_invalid("trading.lead-close", close_v1("exchange_closed_at" => "soon"))
    assert_invalid("trading.lead-close", close_v1("close_price" => "-3"))
    assert_invalid("trading.lead-close", close_v1("owner_ref" => "private"))
    assert_invalid("trading.lead-close", close_v1("schema_version" => "trading-lab.lead-close.v2"))
  end

  def test_loss_streak_counts_in_ukrainian_and_lists_the_results_newest_first
    text = render("trading.lead-loss-streak", streak_v1)[1]
    assert_includes text, "⚠️ Трейдер #{TRADER} програв 3 угоди поспіль"
    assert_includes text, "Результати на маржу, від останньої: -20.00% · -10.00% · -30.00%"
    assert_includes text, "Останнє закриття 2026-11-30 12:01:25 UTC"
    assert_includes render("trading.lead-loss-streak", streak_v1("losses" => 2, "pnl_ratios" => %w[-0.2 -0.1]))[1],
                    "програв 2 угоди"
    assert_includes render("trading.lead-loss-streak", streak_v1("losses" => 5, "pnl_ratios" => %w[-0.2]))[1],
                    "програв 5 угод"
    assert_includes render("trading.lead-loss-streak", streak_v1("losses" => 21, "pnl_ratios" => %w[-0.2]))[1],
                    "програв 21 угоду"
    assert_includes render("trading.lead-loss-streak", streak_v1("losses" => 12, "pnl_ratios" => %w[-0.2]))[1],
                    "програв 12 угод"
  end

  def test_loss_streak_fails_closed
    assert_invalid("trading.lead-loss-streak", streak_v1("pnl_ratios" => %w[-0.2 0.1]))
    assert_invalid("trading.lead-loss-streak", streak_v1("pnl_ratios" => []))
    assert_invalid("trading.lead-loss-streak", streak_v1("pnl_ratios" => %w[-0.1] * 6, "losses" => 6))
    assert_invalid("trading.lead-loss-streak", streak_v1("losses" => 2))
    assert_invalid("trading.lead-loss-streak", streak_v1("after" => "7"))
    assert_invalid("trading.lead-loss-streak", streak_v1("losses" => 0))
  end

  def test_the_record_counts_trades_in_the_form_the_number_asks_for
    { 21 => "21 угода", 34 => "34 угоди", 11 => "11 угод", 85 => "85 угод" }.each do |count, words|
      text = render("trading.lead-close", close_v1("trader_record" => RECORD.merge("trades_measured" => count)))[1]
      assert_includes text, "· #{words} ·", count
    end
  end

  def test_every_card_is_one_chunk_without_private_identifiers
    [["trading.lead-opening", opening_v2], ["trading.lead-close", close_v1],
     ["trading.lead-loss-streak", streak_v1]].each do |kind, payload|
      status, text, = render(kind, payload)
      assert_equal 0, status
      refute_match(/owner|chat_id|idempotency/, text)
      assert_operator text.length, :<, 700
    end
  end
end
