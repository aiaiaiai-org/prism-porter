# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "time"

module PrismPorter
  module Rendering
    # A paper observation of an OKX lead opening. v1 states the opening and how late the lab saw it;
    # v2 is the short card: side, asset, leverage and margin; the trader's entry against the price a
    # follower could have had at the signal, and how late it came; the trader's record; who the trader
    # is. It carries no order instructions; the owner reference stays in Market.
    class TradingLeadOpeningRenderer
      R = TradingLeadReading
      T = TradingLeadText
      SCHEMA = "trading-lab.lead-opening.v1".freeze
      SCHEMA_V2 = "trading-lab.lead-opening.v2".freeze
      KEYS = %w[
        schema_version venue trader_code instrument side exchange_opened_at observed_at detection_lag_seconds
      ].sort.freeze
      KEYS_V2 = (KEYS + %w[stake quote trader_record]).sort.freeze
      QUOTE_KEYS = %w[status last bid ask entry_price entry_slippage_bps exchange_updated_at fetched_at].sort.freeze
      QUOTE_STATUSES = %w[fresh stale unavailable missing].freeze
      SLIPPAGE = /\A-?\d{1,7}(?:\.\d{1,2})?\z/

      def render(envelope)
        payload = envelope.payload
        validate_contract(payload)
        Domain::Presentation.new(text: lines(payload).join("\n"), preview_url: R.avatar(payload))
      end

      private

      def validate_contract(payload)
        valid = payload.is_a?(Hash) && payload["venue"] == "OKX" &&
                ((payload["schema_version"] == SCHEMA && R.base_keys(payload) == KEYS) ||
                 (payload["schema_version"] == SCHEMA_V2 && R.base_keys(payload) == KEYS_V2))
        raise InvalidArtifact, "unsupported trading lead opening" unless valid
      end

      def lines(payload)
        return [*heading(payload), *timing(payload)] unless payload["schema_version"] == SCHEMA_V2

        stake = R.stake(payload["stake"])
        [T.position_head(payload, stake), *margin(stake), entry_line(stake, quote(payload), lag(payload)),
         T.short_record(R.record(payload["trader_record"])), T.short_footer(payload)]
      end

      # The trader's own margin on a line of its own, or nothing when OKX hides it.
      def margin(stake)
        stake["margin"] ? ["Маржа трейдера: #{T.plain(stake['margin'])} USDT"] : []
      end

      def heading(payload)
        [T::HEADLINE, "OKX · #{R.instrument(payload)} · #{R.side(payload)}", "Трейдер #{R.trader_label(payload)}"]
      end

      def timing(payload)
        opened = R.timestamp(payload["exchange_opened_at"])
        observed = R.timestamp(payload["observed_at"])
        lag = R.match(payload["detection_lag_seconds"], /\A[0-9]{1,3}(?:\.[0-9]{1,3})?\z/)
        unless observed >= opened && ((observed - opened) - lag.to_f).abs <= 0.001
          raise InvalidArtifact, "inconsistent trading observation times"
        end

        ["Відкрито #{T.utc(opened)}", "Сигнал через #{T.duration(Rational(lag).round.to_s)}"]
      end

      # How late the lab saw the opening, after checking the two times agree with it.
      def lag(payload)
        timing(payload)
        Rational(payload["detection_lag_seconds"]).round.to_s
      end

      def quote(payload)
        quote = payload["quote"]
        R.exact_keys!(quote, QUOTE_KEYS, "quote")
        R.invalid!("unknown quote status") unless QUOTE_STATUSES.include?(quote["status"])
        quote_values!(quote)
        priced = quote["entry_price"] || quote["entry_slippage_bps"]
        R.invalid!("an entry price needs a fresh quote") if priced && quote["status"] != "fresh"
        quote
      end

      def quote_values!(quote)
        %w[last bid ask entry_price].each { |key| R.optional(quote[key], R::POSITIVE) }
        R.optional(quote["entry_slippage_bps"], SLIPPAGE)
        %w[exchange_updated_at fetched_at].each { |key| R.timestamp(quote[key]) if quote[key] }
      end

      # The trader's entry, the price a follower could have had at the signal and how much better or worse
      # that was, and how late the signal came.
      def entry_line(stake, quote, lag)
        entry = stake["open_price"] ? "Вхід #{T.plain(stake['open_price'])}" : "Вхід трейдера не показано"
        late = "сигнал через #{T.duration(lag)}"
        return "#{entry} · котирування на сигналі немає · #{late}" unless quote["entry_price"]

        "#{entry} → #{T.plain(quote['entry_price'])} на сигналі#{slippage(quote['entry_slippage_bps'])} · #{late}"
      end

      # Positive bps mean a follower would have entered worse than the trader.
      def slippage(bps)
        return "" if bps.nil?

        value = Rational(bps)
        return " · як у трейдера" if value.zero?

        " · на #{T.plain(format('%.2f', value.abs / 100))}% #{value.positive? ? 'гірше' : 'краще'}"
      end
    end
  end
end
