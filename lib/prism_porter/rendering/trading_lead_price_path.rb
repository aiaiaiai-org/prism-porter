# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

module PrismPorter
  module Rendering
    # The way the price of a closed lead position went: the trader's entry, the price when this owner
    # heard of the opening, the trader's exit. Each step is marked by how it moved for the trader (a
    # fall is good for a short): 🔝 for, ⬇️ against, ⏬ 1% or more against, ↕️ within 0.1%; the close
    # by whether the trader made (📈) or lost (📉) money. Nothing is marked where a price is unknown.
    module TradingLeadPricePath
      T = TradingLeadText
      STILL = Rational(1, 1000)
      SHARP = Rational(1, 100)

      module_function

      def call(payload, stake)
        entry = stake["open_price"]
        delivered = payload.dig("at_delivery", "mark_price")
        short = payload["side"] == "short"
        steps = ["Вхід #{price(entry)}"]
        steps << "при доставці #{price(delivered)}#{move(entry, delivered, short)}" if delivered
        steps << "вихід #{price(payload['close_price'])}#{move(delivered || entry, payload['close_price'], short)}"
        "#{steps.join(' → ')}#{outcome(payload['trader_return'])}"
      end

      def price(value)
        value ? T.plain(value) : "—"
      end

      def move(from, to, short)
        return "" unless from && to && Rational(from).positive?

        change = (Rational(to) - Rational(from)) / Rational(from)
        change = -change if short
        return " ↕️" if change.abs < STILL

        " #{mark(change)}"
      end

      def mark(change)
        return "🔝" if change.positive?

        change <= -SHARP ? "⏬" : "⬇️"
      end

      def outcome(result)
        return "" if result.nil? || Rational(result).zero?

        Rational(result).positive? ? " · 📈" : " · 📉"
      end
    end
  end
end
