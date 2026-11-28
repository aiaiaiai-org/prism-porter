# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "time"

module PrismPorter
  module Rendering
    class TradingLeadOpeningRenderer
      SCHEMA = "trading-lab.lead-opening.v1".freeze
      KEYS = %w[
        schema_version venue trader_code instrument side exchange_opened_at observed_at detection_lag_seconds
      ].sort.freeze
      SIDES = { "long" => "LONG", "short" => "SHORT" }.freeze

      def render(envelope)
        payload = envelope.payload
        validate_contract(payload)
        Domain::Presentation.new(text: [*heading(payload), *timing(payload)].join("\n"))
      end

      private

      def validate_contract(payload)
        valid = payload.is_a?(Hash) && payload.keys.sort == KEYS &&
                payload["schema_version"] == SCHEMA && payload["venue"] == "OKX"
        raise InvalidArtifact, "unsupported trading lead opening" unless valid
      end

      def heading(payload)
        trader = match(payload["trader_code"], /\A(?:[A-Za-z0-9]{16}|[0-9]{18})\z/)
        instrument = match(payload["instrument"], /\A[A-Z0-9]{1,20}-[A-Z0-9]{2,10}-SWAP\z/)
        side = SIDES.fetch(payload["side"]) { raise InvalidArtifact, "unknown trading side" }
        ["Trading Lab · Паперове спостереження", "OKX · #{instrument} · #{side}", "Трейдер #{trader}"]
      end

      def timing(payload)
        opened = timestamp(payload["exchange_opened_at"])
        observed = timestamp(payload["observed_at"])
        lag = match(payload["detection_lag_seconds"], /\A[0-9]{1,3}(?:\.[0-9]{1,3})?\z/)
        unless observed >= opened && ((observed - opened) - lag.to_f).abs <= 0.001
          raise InvalidArtifact, "inconsistent trading observation times"
        end

        ["Відкрито #{opened.strftime('%Y-%m-%d %H:%M:%S')} UTC",
         "Trading Lab зафіксував відкриття через #{lag.sub(/\.0+\z/, '')} с"]
      end

      def match(value, pattern)
        raise InvalidArtifact, "invalid trading lead opening field" unless value.is_a?(String) && pattern.match?(value)

        value
      end

      def timestamp(value)
        Time.iso8601(match(value, /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z\z/)).utc
      rescue ArgumentError
        raise InvalidArtifact, "invalid trading lead opening timestamp"
      end
    end
  end
end
