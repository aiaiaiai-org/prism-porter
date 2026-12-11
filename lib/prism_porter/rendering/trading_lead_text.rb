# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

module PrismPorter
  module Rendering
    # The plain-text forms the lead cards share: a number, a time, a stake and the trader's record.
    # Everything here takes values TradingLeadReading has already accepted.
    module TradingLeadText
      HEADLINE = "Trading Lab · Паперове спостереження".freeze
      DISCLAIMER = "Лише інформація, не порада. Рішення за вами.".freeze
      RECORD_HEADS = {
        "not_copyable" => "🔴 Трейдер: не копіюється · підписник у мінусі",
        "mixed" => "🟡 Трейдер: змішаний",
        "rarely_misses" => "🟢 Трейдер: рідко промазує"
      }.freeze
      STAKE_PARTS = {
        "margin" => ->(value) { "маржа #{plain(value)} USDT" },
        "leverage" => ->(value) { "плече #{plain(value)}×" },
        "size" => ->(value) { "розмір #{plain(value)}" },
        "open_price" => ->(value) { "вхід #{plain(value)}" }
      }.freeze

      module_function

      # A decimal the reader has accepted, without trailing zeros: 20.0 -> "20", 0.5000 -> "0.5"
      def plain(value)
        return value unless value.include?(".")

        value = value[0...-1] while value.end_with?("0")
        value.delete_suffix(".")
      end

      def percent(value, digits: 2, signed: true)
        number = (Rational(value) * 100).round(digits)
        text = format("%.#{digits}f", number)
        signed && number.positive? ? "+#{text}" : text
      end

      def utc(time)
        "#{time.strftime('%Y-%m-%d %H:%M:%S')} UTC"
      end

      def stake_text(stake, with_price: false)
        keys = with_price ? STAKE_PARTS.keys : STAKE_PARTS.keys - ["open_price"]
        parts = keys.filter_map { |key| stake[key] && STAKE_PARTS.fetch(key).call(stake[key]) }
        parts.empty? ? "OKX її не показує" : parts.join(" · ")
      end

      def duration(seconds)
        hours, rest = Integer(seconds, 10).divmod(3600)
        minutes, secs = rest.divmod(60)
        parts = [["год", hours], ["хв", minutes], ["с", secs]].select { |_, count| count.positive? }
        parts = [["с", 0]] if parts.empty?
        parts.first(2).map { |unit, count| "#{count} #{unit}" }.join(" ")
      end

      def plural(count, one, few, many)
        return many if (11..14).cover?(count % 100)

        { 1 => one, 2 => few, 3 => few, 4 => few }.fetch(count % 10, many)
      end

      SHORT_HEADS = {
        "not_copyable" => "🔴 не копіюється",
        "mixed" => "🟡 змішаний",
        "rarely_misses" => "🟢 рідко промазує"
      }.freeze
      SIDE_MARKS = { "LONG" => "🟢", "SHORT" => "🔴" }.freeze

      # BTC for BTC-USDT-SWAP; any other settlement keeps its full name, so nothing is ever ambiguous.
      def asset(instrument)
        instrument.end_with?("-USDT-SWAP") ? instrument.delete_suffix("-USDT-SWAP") : instrument
      end

      # The side, the asset and the leverage: what a card is about, in one glance.
      def position_head(payload, stake, mark: nil)
        side = TradingLeadReading.side(payload)
        head = "#{mark || SIDE_MARKS.fetch(side)} #{side} #{asset(TradingLeadReading.instrument(payload))}"
        stake["leverage"] ? "#{head} · #{plain(stake['leverage'])}×" : head
      end

      # The trader's record in one short line.
      def short_record(record)
        count = record["trades_measured"]
        return "⏳ #{count}/#{record['min_trades']} угод · мало даних" if record["verdict"] == "insufficient_data"

        average = record["average_return"] && "#{percent(record['average_return'])}%/угоду"
        trades = "#{count} #{plural(count, 'угода', 'угоди', 'угод')}"
        [short_hit(record) || SHORT_HEADS.fetch(record["verdict"]), trades, average].compact.join(" · ")
      end

      def short_hit(record)
        return unless record["hit_rate"]

        rate = percent(record["hit_rate"], digits: 0, signed: false)
        "Прибуткові симуляції: #{rate}%"
      end

      # Who the trader is, shortened, and that this is a paper observation. The full disclaimer stays in
      # the long cards; a compact card has no headline, so this marker is its only one.
      def short_footer(payload)
        "OKX · трейдер #{who(payload)} · паперове спостереження"
      end

      def footer(payload)
        [record_line(TradingLeadReading.record(payload["trader_record"])),
         "OKX · трейдер #{TradingLeadReading.trader_label(payload)} · паперове спостереження", DISCLAIMER]
      end

      # A name with the short code in brackets, or the short code alone when the lab gave no name.
      def who(payload)
        return "…#{TradingLeadReading.trader(payload)[-4..]}" if TradingLeadReading.trader_name(payload).nil?

        TradingLeadReading.trader_label(payload)
      end

      def record_line(record)
        count = record["trades_measured"]
        if record["verdict"] == "insufficient_data"
          return "⏳ Трейдер: мало даних · #{count} з #{record['min_trades']} угод"
        end

        head = RECORD_HEADS.fetch(record["verdict"])
        trades = "#{count} #{plural(count, 'угода', 'угоди', 'угод')}"
        [head, hit_text(record), trades, average_text(record)].compact.join(" · ")
      end

      def hit_text(record)
        return unless record["hit_rate"] && record["hit_rate_lower_bound"]

        "влучання #{percent(record['hit_rate'], digits: 0, signed: false)}% " \
          "(не менше #{percent(record['hit_rate_lower_bound'], digits: 0, signed: false)}%)"
      end

      def average_text(record)
        record["average_return"] && "середній #{percent(record['average_return'])}% на угоду"
      end
    end
  end
end
