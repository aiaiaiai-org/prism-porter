# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "time"

module PrismPorter
  module Rendering
    # A paper observation of an OKX lead opening. v1 states the opening and how late the lab saw it;
    # v2 adds the trader's stake, the entry a follower could have had at the moment of the signal
    # and the trader's record. It carries no order instructions; the owner reference stays in Market.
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
        body = lines(payload)
        opening = /\Atrading-lab-lead-opening-([1-9]\d{0,17})\z/.match(envelope.artifact_id)
        if opening && payload["schema_version"] == SCHEMA_V2
          body << "Працюємо? Стежити за цією позицією: https://t.me/zeroxda_market_bot?start=focus_#{opening[1]}"
        end
        Domain::Presentation.new(text: body.join("\n"))
      end

      private

      def validate_contract(payload)
        valid = payload.is_a?(Hash) && payload["venue"] == "OKX" &&
                ((payload["schema_version"] == SCHEMA && payload.keys.sort == KEYS) ||
                 (payload["schema_version"] == SCHEMA_V2 && payload.keys.sort == KEYS_V2))
        raise InvalidArtifact, "unsupported trading lead opening" unless valid
      end

      def lines(payload)
        return [*heading(payload), *timing(payload)] unless payload["schema_version"] == SCHEMA_V2

        ["Трейдер відкрив позицію · #{R.instrument(payload)} · #{R.side(payload)}",
         entry_line(quote(payload)), *timing(payload), "",
         "Ставка трейдера: #{T.stake_text(R.stake(payload['stake']), with_price: true)}",
         *T.footer(payload)]
      end

      def heading(payload)
        [T::HEADLINE, "OKX · #{R.instrument(payload)} · #{R.side(payload)}", "Трейдер #{R.trader(payload)}"]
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

      def entry_line(quote)
        return "Котирування на момент сигналу: немає даних" unless quote["entry_price"]

        "Котирування на момент сигналу: #{T.plain(quote['entry_price'])} #{slippage(quote['entry_slippage_bps'])}"
      end

      # Positive bps mean a follower would have entered worse than the trader.
      def slippage(bps)
        return "(котирування OKX на момент сигналу)" if bps.nil?

        value = Rational(bps)
        return "(як у трейдера)" if value.zero?

        "(на #{T.plain(format('%.4f', value.abs / 100))}% #{value.positive? ? 'гірше' : 'краще'}, ніж у трейдера)"
      end
    end
  end
end
