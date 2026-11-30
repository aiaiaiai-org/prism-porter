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
      KEYS = %w[
        schema_version venue trader_code instrument side stake close_price exchange_opened_at exchange_closed_at
        observed_at held_seconds trader_return trader_return_levered follower_return follower_unmeasured_reason
        trader_record
      ].sort.freeze
      RETURNS = %w[trader_return trader_return_levered follower_return].freeze
      REASONS = {
        "no_entry_quote" => "немає свіжого котирування OKX на вході",
        "no_exit_quote" => "немає свіжого котирування OKX на виході",
        "unknown_side" => "напрям позиції невідомий",
        "not_seen_opening" => "позиція вже була відкрита, коли Trading Lab почав стежити"
      }.freeze

      def render(envelope)
        payload = envelope.payload
        validate_contract(payload)
        stake = R.stake(payload["stake"])
        closed = R.timestamp(payload["exchange_closed_at"])
        lines = [*heading(payload, stake), *results(payload, stake), timing(payload, closed),
                 T.record_line(R.record(payload["trader_record"])), T::DISCLAIMER]
        Domain::Presentation.new(text: lines.join("\n"))
      end

      private

      def validate_contract(payload)
        raise InvalidArtifact, "unsupported trading lead close" unless R.contract?(payload, SCHEMA, KEYS)

        R.optional(payload["close_price"], R::POSITIVE)
        RETURNS.each { |key| R.optional(payload[key], R::SIGNED) }
        validate_follower(payload)
      end

      # A follower's result and the reason there is none exclude each other.
      def validate_follower(payload)
        reason = payload["follower_unmeasured_reason"]
        R.invalid!("unknown follower reason") unless reason.nil? || REASONS.key?(reason)
        R.invalid!("a follower result and its absence together") if payload["follower_return"].nil? == reason.nil?
      end

      def heading(payload, stake)
        ["Trading Lab · Паперове спостереження", "OKX · #{R.instrument(payload)} · #{R.side(payload)} · ЗАКРИТО",
         "Трейдер #{R.trader(payload)}", "Ставка трейдера: #{T.stake_text(stake)}"]
      end

      def results(payload, stake)
        entry = stake["open_price"] ? T.plain(stake["open_price"]) : "—"
        exit_price = payload["close_price"] ? T.plain(payload["close_price"]) : "—"
        ["Вхід #{entry} → вихід #{exit_price}", trader_line(payload, stake), follower_line(payload)]
      end

      def trader_line(payload, stake)
        return "Результат трейдера: не обчислити без ціни входу або виходу" unless payload["trader_return"]

        line = "Результат трейдера: #{T.percent(payload['trader_return'])}% до ціни"
        return line unless payload["trader_return_levered"] && stake["leverage"]

        "#{line} · ≈ #{T.percent(payload['trader_return_levered'])}% на маржу при плечі #{T.plain(stake['leverage'])}×"
      end

      def follower_line(payload)
        unless payload["follower_return"]
          return "Для підписника: не оцінено · #{REASONS.fetch(payload['follower_unmeasured_reason'])}"
        end

        "Для підписника за котируваннями OKX: #{T.percent(payload['follower_return'])}% до ціни після комісій"
      end

      def timing(payload, closed)
        R.timestamp(payload["observed_at"])
        opened = payload["exchange_opened_at"] && R.timestamp(payload["exchange_opened_at"])
        held = R.optional(payload["held_seconds"], /\A\d{1,9}\z/)
        return "Закрито #{T.utc(closed)}" unless held

        R.invalid!("inconsistent trading close times") unless opened && ((closed - opened) - held.to_i).abs <= 1
        "Утримання #{T.duration(held)} · закрито #{T.utc(closed)}"
      end
    end
  end
end
