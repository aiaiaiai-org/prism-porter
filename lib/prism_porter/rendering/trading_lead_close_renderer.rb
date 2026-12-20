# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

module PrismPorter
  module Rendering
    # A confirmed close of an OKX lead position, as a paper observation: what the trader made and
    # what a follower acting on the lab's signals would have made. It states results and carries no
    # order instruction. The owner reference stays in Market.
    class TradingLeadCloseRenderer
      R = TradingLeadReading
      T = TradingLeadText
      SCHEMA = "trading-lab.lead-close.v1".freeze
      SCHEMA_V2 = "trading-lab.lead-close.v2".freeze
      KEYS = %w[
        schema_version venue trader_code instrument side stake close_price exchange_opened_at exchange_closed_at
        observed_at held_seconds trader_return trader_return_levered follower_return follower_unmeasured_reason
        trader_record
      ].sort.freeze
      # v2 adds the price at which the opening reached this owner, or null when it never did.
      KEYS_V2 = (KEYS + %w[at_delivery]).sort.freeze
      DELIVERY_KEYS = %w[mark_price observed_at].freeze
      RETURNS = %w[trader_return trader_return_levered follower_return].freeze
      REASONS = {
        "no_entry_quote" => "немає свіжого котирування OKX на вході",
        "no_exit_quote" => "немає свіжого котирування OKX на виході",
        "late_entry" => "Trading Lab побачив відкриття надто пізно, щоб повторити його",
        "late_exit" => "Trading Lab побачив закриття надто пізно, щоб повторити його",
        "unknown_side" => "напрям позиції невідомий",
        "not_seen_opening" => "позиція вже була відкрита, коли Trading Lab почав стежити"
      }.freeze

      def render(envelope)
        payload = envelope.payload
        validate_contract(payload)
        stake = R.stake(payload["stake"])
        closed = R.timestamp(payload["exchange_closed_at"])
        Domain::Presentation.new(text: lines(payload, stake, closed).join("\n"), preview_url: R.avatar(payload))
      end

      private

      def lines(payload, stake, closed)
        head = "#{T.position_head(payload, stake, mark: '🔀')} · трейдер закрив"
        head += TradingLeadPricePath.outcome(payload["trader_return"])
        [head, results(payload, stake), "Комісії трейдера: даних немає",
         follower_line(payload), timing(payload, closed),
         T.short_record(R.record(payload["trader_record"])), footer(payload)]
      end

      # The close repeats no suffix of the opening card: only who the trader is.
      def footer(payload)
        "OKX · трейдер #{T.who(payload)}"
      end

      def validate_contract(payload)
        valid = R.contract?(payload, SCHEMA, KEYS) || R.contract?(payload, SCHEMA_V2, KEYS_V2)
        raise InvalidArtifact, "unsupported trading lead close" unless valid

        R.optional(payload["close_price"], R::POSITIVE)
        RETURNS.each { |key| R.optional(payload[key], R::SIGNED) }
        validate_follower(payload)
        validate_delivery(payload["at_delivery"])
      end

      def validate_delivery(delivery)
        return if delivery.nil?

        R.exact_keys!(delivery, DELIVERY_KEYS, "delivery")
        R.match(delivery["mark_price"], R::POSITIVE)
        R.timestamp(delivery["observed_at"])
      end

      # A follower's result and the reason there is none exclude each other.
      def validate_follower(payload)
        reason = payload["follower_unmeasured_reason"]
        R.invalid!("unknown follower reason") unless reason.nil? || REASONS.key?(reason)
        R.invalid!("a follower result and its absence together") if payload["follower_return"].nil? == reason.nil?
      end

      # Entry to exit and what the trader made, on the price and on the margin.
      def results(payload, stake)
        "#{path(payload, stake)}\n#{price_change(payload, stake)}\n#{trader_text(payload, stake)}"
      end

      # v1 names entry and exit; v2 the way the price went, through the moment this owner heard of it.
      def path(payload, stake)
        return TradingLeadPricePath.call(payload, stake) if payload["schema_version"] == SCHEMA_V2

        "Вхід #{T.plain(stake['open_price'] || '—')} → вихід #{T.plain(payload['close_price'] || '—')}"
      end

      def price_change(payload, stake)
        entry = stake["open_price"]
        exit_price = payload["close_price"]
        label = "Зміна ціни #{T.asset(R.instrument(payload))}:"
        # The format also admits a zero price; a change from zero is not a number, so it is not shown as one.
        return "#{label} не обчислено" unless entry && exit_price && Rational(entry).positive?

        change = (Rational(exit_price) - Rational(entry)) / Rational(entry)
        "#{label} #{T.percent(change)}%"
      end

      # The trader's result on the price, unlevered, and the estimate of what that made on the margin.
      def trader_text(payload, stake)
        return "Результат позиції: не обчислено" unless payload["trader_return"]

        text = "Результат позиції: #{T.percent(payload['trader_return'])}% без плеча"
        return text unless payload["trader_return_levered"] && stake["leverage"]

        "#{text}\nРезультат на маржу: ≈ #{T.percent(payload['trader_return_levered'])}% до комісій"
      end

      def follower_line(payload)
        result = payload["follower_return"]
        return "Симуляція підписника: #{T.percent(result)}% без плеча після комісій" if result

        "Підписник: не оцінено · #{REASONS.fetch(payload['follower_unmeasured_reason'])}"
      end

      def timing(payload, closed)
        R.timestamp(payload["observed_at"])
        opened = payload["exchange_opened_at"] && R.timestamp(payload["exchange_opened_at"])
        held = R.optional(payload["held_seconds"], /\A\d{1,9}\z/)
        return "Закрито #{T.utc(closed)}" unless held

        R.invalid!("inconsistent trading close times") unless opened && ((closed - opened) - held.to_i).abs <= 1
        "Утримання #{T.duration(held)} · закрито #{closed.strftime('%Y-%m-%d %H:%M')} UTC"
      end
    end
  end
end
