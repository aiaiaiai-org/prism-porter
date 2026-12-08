# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

module PrismPorter
  module Rendering
    # A followed OKX lead trader's consecutive losing closes, as a paper observation. It states the
    # facts and the trader's record, and carries no order instruction.
    class TradingLeadLossStreakRenderer
      R = TradingLeadReading
      T = TradingLeadText
      SCHEMA = "trading-lab.lead-loss-streak.v1".freeze
      KEYS = %w[schema_version venue trader_code losses last_closed_at pnl_ratios observed_at trader_record].sort.freeze
      MAX_SHOWN = 5

      def render(envelope)
        payload = envelope.payload
        validate_contract(payload)
        R.timestamp(payload["observed_at"])
        Domain::Presentation.new(text: lines(payload).join("\n"), preview_url: R.avatar(payload))
      end

      private

      def validate_contract(payload)
        raise InvalidArtifact, "unsupported trading lead loss streak" unless R.contract?(payload, SCHEMA, KEYS)

        losses = R.integer(payload["losses"], 1..1_000_000)
        ratios = payload["pnl_ratios"]
        valid = ratios.is_a?(Array) && (1..MAX_SHOWN).cover?(ratios.size) && ratios.size <= losses
        R.invalid!("invalid trading loss streak results") unless valid && ratios.all? { |ratio| loss?(ratio) }
      end

      def loss?(ratio)
        R.match(ratio, R::SIGNED) && Rational(ratio).negative?
      end

      def lines(payload)
        losses = payload["losses"]
        noun = T.plural(losses, "угоду", "угоди", "угод")
        results = payload["pnl_ratios"].map { |ratio| "#{T.percent(ratio)}%" }.join(" · ")
        [T::HEADLINE, "⚠️ Трейдер #{R.trader_label(payload)} програв #{losses} #{noun} поспіль",
         "Останнє закриття #{T.utc(R.timestamp(payload['last_closed_at']))}",
         "Результати на маржу, від останньої: #{results}", T.record_line(R.record(payload["trader_record"])), T::DISCLAIMER]
      end
    end
  end
end
